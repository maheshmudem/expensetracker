import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// The "Details" card: merchant or source, account(s), date and note.
class ExpenseFormFieldsWidget extends StatelessWidget {
  /// Creates the card for a transaction of [type].
  const ExpenseFormFieldsWidget({
    super.key,
    required this.type,
    required this.merchantController,
    required this.noteController,
    required this.selectedDate,
    required this.onDateTap,
    required this.accountName,
    required this.onAccountTap,
    this.toAccountName,
    this.onToAccountTap,
  });

  /// Decides which fields are shown and how they are labelled.
  final TransactionType type;

  /// Merchant (expense) or source (income).
  final TextEditingController merchantController;

  /// Free text note.
  final TextEditingController noteController;

  /// Calendar day of the transaction.
  final DateTime selectedDate;

  /// Opens the date picker.
  final VoidCallback onDateTap;

  /// Name of the chosen (source) account, or `null` when none is chosen.
  final String? accountName;

  /// Opens the picker for the (source) account.
  final VoidCallback onAccountTap;

  /// Name of the destination account of a transfer.
  final String? toAccountName;

  /// Opens the picker for the destination account of a transfer.
  final VoidCallback? onToAccountTap;

  bool get _isTransfer => type == TransactionType.transfer;

  bool get _isIncome => type == TransactionType.income;

  InputDecoration _decoration({
    required String labelText,
    required String hintText,
    required Widget prefixIcon,
    bool alignLabelWithHint = false,
  }) {
    return InputDecoration(
      labelText: labelText,
      hintText: hintText,
      alignLabelWithHint: alignLabelWithHint,
      prefixIcon: prefixIcon,
      filled: true,
      fillColor: AppTheme.backgroundLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.outlineLight, width: 1),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.outlineLight, width: 1),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppTheme.primary, width: 2),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
        children: [
          if (!_isTransfer) ...[
            // Merchant (expense) / Source (income) field
            TextFormField(
              key: const Key('merchant_field'),
              controller: merchantController,
              inputFormatters: [LengthLimitingTextInputFormatter(80)],
              style: AppFonts.ibmPlexSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
              decoration: _decoration(
                labelText: _isIncome ? 'Source' : 'Merchant',
                hintText: _isIncome
                    ? 'e.g. Employer or client'
                    : 'e.g. Whole Foods Market',
                prefixIcon: Icon(
                  _isIncome
                      ? Icons.account_balance_outlined
                      : Icons.store_outlined,
                  size: 20,
                ),
              ),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? (_isIncome ? 'Enter a source' : 'Enter a merchant name')
                  : null,
            ),
            const SizedBox(height: 12),
          ],
          // Account field(s)
          _PickerField(
            key: const Key('account_picker'),
            icon: Icons.account_balance_wallet_outlined,
            label: _isTransfer ? 'From account' : 'Account',
            value: accountName,
            onTap: onAccountTap,
          ),
          const SizedBox(height: 12),
          if (_isTransfer) ...[
            _PickerField(
              key: const Key('to_account_picker'),
              icon: Icons.swap_horiz_rounded,
              label: 'To account',
              value: toAccountName,
              onTap: onToAccountTap,
            ),
            const SizedBox(height: 12),
          ],
          // Date field
          InkWell(
            key: const Key('date_picker'),
            onTap: onDateTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: AppTheme.backgroundLight,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.outlineLight),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    size: 20,
                    color: Color(0xFF888888),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      DateFormat('MMMM d, yyyy').format(selectedDate),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.expand_more_rounded,
                    size: 20,
                    color: Color(0xFF888888),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Note field
          TextFormField(
            key: const Key('note_field'),
            controller: noteController,
            maxLines: 3,
            minLines: 2,
            inputFormatters: [LengthLimitingTextInputFormatter(500)],
            style: AppFonts.ibmPlexSans(fontSize: 14),
            decoration: _decoration(
              labelText: 'Note (optional)',
              hintText: switch (type) {
                TransactionType.expense => 'Add a note about this expense...',
                TransactionType.income => 'Add a note about this income...',
                TransactionType.transfer => 'Add a note about this transfer...',
              },
              alignLabelWithHint: true,
              prefixIcon: const Padding(
                padding: EdgeInsets.only(bottom: 32),
                child: Icon(Icons.notes_rounded, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A tappable field in the style of the date field, with a small label
/// above its value.
class _PickerField extends StatelessWidget {
  const _PickerField({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String? value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: AppTheme.backgroundLight,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.outlineLight),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: const Color(0xFF888888)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value ?? 'Select account',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: value == null
                          ? theme.colorScheme.onSurfaceVariant
                          : theme.colorScheme.onSurface,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.expand_more_rounded,
              size: 20,
              color: Color(0xFF888888),
            ),
          ],
        ),
      ),
    );
  }
}
