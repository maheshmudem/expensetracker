import 'dart:async';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

/// Preset reminder lead times in days (`null` disables reminders).
const List<int?> _reminderOptions = [null, 0, 1, 3, 7];

/// Bottom sheet for creating or editing a [RecurringRule].
class RecurringSheet extends ConsumerStatefulWidget {
  /// Creates the sheet. Pass [rule] to edit an existing rule.
  const RecurringSheet({this.rule, super.key});

  /// Rule being edited, or `null` when creating a new rule.
  final RecurringRule? rule;

  @override
  ConsumerState<RecurringSheet> createState() => _RecurringSheetState();
}

class _RecurringSheetState extends ConsumerState<RecurringSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _merchantCtrl;
  late final TextEditingController _noteCtrl;
  late final TextEditingController _intervalCtrl;

  late TransactionType _type;
  late Frequency _frequency;
  late String _startDate;
  String? _endDate;
  int? _remindDaysBefore;
  String? _accountId;
  String? _transferAccountId;
  String? _categoryId;

  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final rule = widget.rule;
    final money = ref.read(moneyFormatterProvider);
    _type = rule?.type ?? TransactionType.expense;
    _frequency = rule?.frequency ?? Frequency.monthly;
    _startDate = rule?.startDate ?? LocalDate.of(clock.now());
    _endDate = rule?.endDate;
    _remindDaysBefore = rule?.remindDaysBefore;
    _accountId = rule?.accountId;
    _transferAccountId = rule?.transferAccountId;
    _categoryId = rule?.categoryId;

    _amountCtrl = TextEditingController(
      text: rule == null ? '' : money.formatPlain(rule.amountMinor),
    );
    _merchantCtrl = TextEditingController(text: rule?.merchant ?? '');
    _noteCtrl = TextEditingController(text: rule?.note ?? '');
    _intervalCtrl = TextEditingController(text: '${rule?.interval ?? 1}');
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _merchantCtrl.dispose();
    _noteCtrl.dispose();
    _intervalCtrl.dispose();
    super.dispose();
  }

  int? _parseAmount(String text) {
    final minor = MoneyParser.tryParse(
      text,
      decimalDigits: ref.read(moneyFormatterProvider).currency.decimalDigits,
    );
    return minor != null && minor > 0 ? minor : null;
  }

  int? _parseInterval(String text) {
    final value = int.tryParse(text.trim());
    if (value == null || value < 1 || value > 365) return null;
    return value;
  }

  String _unitLabel(Frequency f, int interval) {
    final plural = interval != 1;
    return switch (f) {
      Frequency.daily => plural ? 'days' : 'day',
      Frequency.weekly => plural ? 'weeks' : 'week',
      Frequency.monthly => plural ? 'months' : 'month',
      Frequency.yearly => plural ? 'years' : 'year',
    };
  }

  String _reminderLabel(int? days) => switch (days) {
    null => 'None',
    0 => 'Same day',
    1 => '1 day',
    _ => '$days days',
  };

  Future<void> _pickStartDate() async {
    final now = clock.now();
    final initial = LocalDate.parse(_startDate);
    final picked = await showDatePicker(
      context: context,
      currentDate: now,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    final iso = LocalDate.of(picked);
    setState(() {
      _startDate = iso;
      if (_endDate != null && _endDate!.compareTo(iso) < 0) {
        _endDate = iso;
      }
    });
  }

  Future<void> _pickEndDate() async {
    final now = clock.now();
    final start = LocalDate.parse(_startDate);
    final initial = _endDate != null ? LocalDate.parse(_endDate!) : start;
    final picked = await showDatePicker(
      context: context,
      currentDate: now,
      initialDate: initial.isBefore(start) ? start : initial,
      firstDate: start,
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() => _endDate = LocalDate.of(picked));
  }

  String? _resolveAccountId(List<Account> accounts) {
    if (accounts.isEmpty) return null;
    if (_accountId != null && accounts.any((a) => a.id == _accountId)) {
      return _accountId;
    }
    return accounts
        .firstWhere((a) => a.isDefault, orElse: () => accounts.first)
        .id;
  }

  String? _resolveTransferAccountId(
    List<Account> accounts,
    String? sourceAccountId,
  ) {
    if (_type != TransactionType.transfer || accounts.length < 2) return null;
    if (_transferAccountId != null &&
        _transferAccountId != sourceAccountId &&
        accounts.any((a) => a.id == _transferAccountId)) {
      return _transferAccountId;
    }
    for (final a in accounts) {
      if (a.id != sourceAccountId) return a.id;
    }
    return null;
  }

  String? _resolveCategoryId(List<Category> categories) {
    if (_type == TransactionType.transfer || categories.isEmpty) return null;
    if (_categoryId != null && categories.any((c) => c.id == _categoryId)) {
      return _categoryId;
    }
    if (_type == TransactionType.expense) {
      for (final c in categories) {
        if (c.id == 'cat_bills') return c.id;
      }
    }
    return categories.first.id;
  }

  Future<void> _save(List<Account> accounts, List<Category> categories) async {
    if (!_formKey.currentState!.validate()) return;

    final amountMinor = _parseAmount(_amountCtrl.text);
    final interval = _parseInterval(_intervalCtrl.text);
    final accountId = _resolveAccountId(accounts);
    final transferAccountId = _resolveTransferAccountId(accounts, accountId);
    final categoryId = _resolveCategoryId(categories);

    if (amountMinor == null || interval == null) return;
    if (accountId == null) {
      setState(() => _error = 'Add an account before creating a rule.');
      return;
    }

    final draft = RecurringDraft(
      type: _type,
      amountMinor: amountMinor,
      accountId: accountId,
      transferAccountId: _type == TransactionType.transfer
          ? transferAccountId
          : null,
      categoryId: _type == TransactionType.transfer ? null : categoryId,
      merchant: _merchantCtrl.text.trim().isEmpty
          ? null
          : _merchantCtrl.text.trim(),
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      frequency: _frequency,
      interval: interval,
      startDate: _startDate,
      endDate: _endDate,
      remindDaysBefore: _remindDaysBefore,
    );

    final validation = draft.validate();
    if (validation != null) {
      setState(() => _error = validation.message);
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final repo = ref.read(recurringRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    final existing = widget.rule;
    final result = existing == null
        ? await repo.create(draft)
        : await repo.update(existing.id, draft);

    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure.message;
      });
      return;
    }

    if (existing == null) {
      final today = LocalDate.of(clock.now());
      if (draft.startDate.compareTo(today) <= 0) {
        await repo.materializeDue(today);
      }
    }
    unawaited(scheduler.reschedule());
    if (!mounted) return;
    ref.read(hapticsProvider).success();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnack(
      messenger,
      existing == null ? 'Recurring rule added' : 'Recurring rule saved',
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final kind = _type == TransactionType.income
        ? CategoryKind.income
        : CategoryKind.expense;
    final categories = _type == TransactionType.transfer
        ? const <Category>[]
        : (ref.watch(categoriesProvider(kind)).value ?? const <Category>[]);

    final selectedAccountId = _resolveAccountId(accounts);
    final selectedTransferId = _resolveTransferAccountId(
      accounts,
      selectedAccountId,
    );
    final selectedCategoryId = _resolveCategoryId(categories);
    final parsedInterval = _parseInterval(_intervalCtrl.text) ?? 1;

    final reminderChoices = <int?>[
      ..._reminderOptions,
      if (_remindDaysBefore != null &&
          !_reminderOptions.contains(_remindDaysBefore))
        _remindDaysBefore,
    ];

    final isNew = widget.rule == null;

    return Form(
      key: _formKey,
      child: SheetFrame(
        title: isNew ? 'Add Recurring Rule' : 'Edit Recurring Rule',
        children: [
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<TransactionType>(
              key: const Key('recurring_type_segment'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: TransactionType.expense,
                  label: Text('Expense'),
                ),
                ButtonSegment(
                  value: TransactionType.income,
                  label: Text('Income'),
                ),
                ButtonSegment(
                  value: TransactionType.transfer,
                  label: Text('Transfer'),
                ),
              ],
              selected: {_type},
              onSelectionChanged: (selection) {
                ref.read(hapticsProvider).selection();
                setState(() {
                  _type = selection.first;
                  _categoryId = null;
                  _error = null;
                });
              },
              style: SegmentedButton.styleFrom(
                backgroundColor: colors.surfaceMuted,
                selectedBackgroundColor: colors.brandContainer,
                selectedForegroundColor: colors.brand,
                foregroundColor: colors.textSecondary,
                side: BorderSide(color: colors.outline),
                textStyle: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('recurring_amount_field'),
            controller: _amountCtrl,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) => _parseAmount(value ?? '') == null
                ? 'Enter an amount greater than zero'
                : null,
            decoration: InputDecoration(
              labelText: 'Amount',
              hintText: money.formatPlain(0),
              prefixText: money.currency.symbol,
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('recurring_merchant_field'),
            controller: _merchantCtrl,
            textCapitalization: TextCapitalization.words,
            maxLength: 80,
            decoration: const InputDecoration(
              labelText: 'Name / Merchant',
              hintText: 'e.g. Streaming, Rent, Salary',
              counterText: '',
              prefixIcon: Icon(Icons.storefront_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 16),
          SheetLabel(
            _type == TransactionType.transfer ? 'From Account' : 'Account',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final account in accounts)
                ChoiceChip(
                  key: Key('recurring_account_${account.id}'),
                  label: Text(account.name),
                  selected: selectedAccountId == account.id,
                  showCheckmark: false,
                  selectedColor: colors.brandContainer,
                  backgroundColor: colors.surfaceMuted,
                  side: BorderSide.none,
                  labelStyle: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selectedAccountId == account.id
                        ? colors.brand
                        : colors.textSecondary,
                  ),
                  onSelected: (_) {
                    ref.read(hapticsProvider).selection();
                    setState(() => _accountId = account.id);
                  },
                ),
            ],
          ),
          if (_type == TransactionType.transfer) ...[
            const SizedBox(height: 14),
            const SheetLabel('To Account'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final account in accounts)
                  if (account.id != selectedAccountId)
                    ChoiceChip(
                      key: Key('recurring_to_account_${account.id}'),
                      label: Text(account.name),
                      selected: selectedTransferId == account.id,
                      showCheckmark: false,
                      selectedColor: colors.brandContainer,
                      backgroundColor: colors.surfaceMuted,
                      side: BorderSide.none,
                      labelStyle: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: selectedTransferId == account.id
                            ? colors.brand
                            : colors.textSecondary,
                      ),
                      onSelected: (_) {
                        ref.read(hapticsProvider).selection();
                        setState(() => _transferAccountId = account.id);
                      },
                    ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 14),
            const SheetLabel('Category'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final cat in categories)
                  ChoiceChip(
                    key: Key('recurring_category_${cat.id}'),
                    avatar: Icon(
                      CategoryIcons.of(cat.iconKey),
                      size: 16,
                      color: selectedCategoryId == cat.id
                          ? cat.color
                          : colors.textSecondary,
                    ),
                    label: Text(cat.label),
                    selected: selectedCategoryId == cat.id,
                    showCheckmark: false,
                    selectedColor: cat.color.withValues(alpha: 0.16),
                    backgroundColor: colors.surfaceMuted,
                    side: BorderSide(
                      color: selectedCategoryId == cat.id
                          ? cat.color
                          : Colors.transparent,
                    ),
                    labelStyle: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: selectedCategoryId == cat.id
                          ? cat.color
                          : colors.textSecondary,
                    ),
                    onSelected: (_) {
                      ref.read(hapticsProvider).selection();
                      setState(() => _categoryId = cat.id);
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          const SheetLabel('Frequency'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final freq in Frequency.values)
                ChoiceChip(
                  key: Key('recurring_freq_${freq.name}'),
                  label: Text(freq.label),
                  selected: _frequency == freq,
                  showCheckmark: false,
                  selectedColor: colors.brandContainer,
                  backgroundColor: colors.surfaceMuted,
                  side: BorderSide.none,
                  labelStyle: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _frequency == freq
                        ? colors.brand
                        : colors.textSecondary,
                  ),
                  onSelected: (_) {
                    ref.read(hapticsProvider).selection();
                    setState(() => _frequency = freq);
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                'Repeat every',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              SizedBox(
                width: 84,
                child: TextFormField(
                  key: const Key('recurring_interval_field'),
                  controller: _intervalCtrl,
                  keyboardType: TextInputType.number,
                  textAlign: TextAlign.center,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  validator: (value) =>
                      _parseInterval(value ?? '') == null ? '1-365' : null,
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                _unitLabel(_frequency, parsedInterval),
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SheetLabel('Schedule'),
          Row(
            children: [
              Expanded(
                child: _DateFieldTile(
                  key: const Key('recurring_start_date'),
                  label: 'Start date',
                  value: DateFormat(
                    'MMM d, y',
                  ).format(LocalDate.parse(_startDate)),
                  onTap: _pickStartDate,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _DateFieldTile(
                  key: const Key('recurring_end_date'),
                  label: 'End date',
                  value: _endDate == null
                      ? 'Optional'
                      : DateFormat(
                          'MMM d, y',
                        ).format(LocalDate.parse(_endDate!)),
                  isPlaceholder: _endDate == null,
                  onTap: _pickEndDate,
                  onClear: _endDate == null
                      ? null
                      : () => setState(() => _endDate = null),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const SheetLabel('Reminder'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final days in reminderChoices)
                ChoiceChip(
                  key: Key('recurring_remind_${days ?? 'none'}'),
                  label: Text(_reminderLabel(days)),
                  selected: _remindDaysBefore == days,
                  showCheckmark: false,
                  selectedColor: colors.brandContainer,
                  backgroundColor: colors.surfaceMuted,
                  side: BorderSide.none,
                  labelStyle: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _remindDaysBefore == days
                        ? colors.brand
                        : colors.textSecondary,
                  ),
                  onSelected: (_) {
                    ref.read(hapticsProvider).selection();
                    setState(() => _remindDaysBefore = days);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          TextFormField(
            key: const Key('recurring_note_field'),
            controller: _noteCtrl,
            maxLength: 500,
            maxLines: 2,
            minLines: 1,
            decoration: const InputDecoration(
              labelText: 'Note (optional)',
              counterText: '',
              prefixIcon: Icon(Icons.notes_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 22),
          SheetError(_error),
          SheetPrimaryButton(
            key: const Key('recurring_save_button'),
            label: isNew ? 'Add Rule' : 'Save Changes',
            busy: _busy,
            onPressed: () => _save(accounts, categories),
          ),
        ],
      ),
    );
  }
}

class _DateFieldTile extends StatelessWidget {
  const _DateFieldTile({
    required this.label,
    required this.value,
    required this.onTap,
    this.isPlaceholder = false,
    this.onClear,
    super.key,
  });

  final String label;
  final String value;
  final VoidCallback onTap;
  final bool isPlaceholder;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.surfaceMuted,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.outline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    overflow: TextOverflow.ellipsis,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: isPlaceholder
                          ? colors.textTertiary
                          : colors.textPrimary,
                    ),
                  ),
                ],
              ),
            ),
            if (onClear != null)
              GestureDetector(
                key: const Key('recurring_clear_end_date'),
                onTap: onClear,
                child: Icon(
                  Icons.close_rounded,
                  size: 16,
                  color: colors.textSecondary,
                ),
              )
            else
              Icon(
                Icons.calendar_today_outlined,
                size: 15,
                color: colors.textSecondary,
              ),
          ],
        ),
      ),
    );
  }
}
