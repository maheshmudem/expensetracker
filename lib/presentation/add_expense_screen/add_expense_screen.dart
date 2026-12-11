import 'dart:async';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/platform/image_gateway.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/attachments/application/attachment_providers.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/tags/application/tag_providers.dart';
import 'package:expensetracker/features/templates/application/template_providers.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_preset.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/amount_input_widget.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/category_grid_widget.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/expense_form_fields_widget.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/receipt_picker_widget.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/repeat_section_widget.dart';
import 'package:expensetracker/presentation/add_expense_screen/widgets/tags_picker_widget.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/app_bar_widget.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Form that creates a transaction (Add tab) or edits an existing one.
class AddExpenseScreen extends ConsumerStatefulWidget {
  /// Creates the form.
  const AddExpenseScreen({super.key, this.transactionId});

  /// Id of the transaction to edit; `null` creates a new one.
  final String? transactionId;

  @override
  ConsumerState<AddExpenseScreen> createState() => _AddExpenseScreenState();
}

class _AddExpenseScreenState extends ConsumerState<AddExpenseScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _amountController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _merchantController = TextEditingController();

  TransactionType _type = TransactionType.expense;

  /// Selected category; ignored while its kind does not match [_type].
  Category? _category;

  /// Deferred category id from [AddExpensePrefill] while categories load.
  String? _pendingCategoryId;

  /// Chosen (source) account; `null` means "the default account".
  String? _accountId;

  /// Destination account of a transfer.
  String? _toAccountId;

  /// Day picked by the user; `null` means today.
  DateTime? _pickedDate;

  /// Selected tag ids for this transaction.
  final Set<String> _selectedTagIds = {};

  /// Whether edit mode has loaded the initial tags once.
  bool _tagsLoaded = false;

  /// Receipt photos picked in this session and not yet saved.
  final List<PickedImage> _pendingReceipts = [];

  /// Recurring schedule state (create mode only).
  bool _isRecurring = false;
  Frequency _repeatFrequency = Frequency.monthly;
  int _repeatInterval = 1;
  String? _repeatEndDate;
  int? _repeatRemindDays;

  /// The transaction being edited, once it has loaded.
  TransactionEntry? _original;

  bool _isSubmitting = false;

  bool get _isEdit => widget.transactionId != null;

  bool get _isTransfer => _type == TransactionType.transfer;

  bool get _isTablet => MediaQuery.of(context).size.width >= 600;

  @override
  void initState() {
    super.initState();

    final id = widget.transactionId;
    if (id != null) {
      ref.listenManual(transactionByIdProvider(id), (_, next) {
        final entry = next.value;
        if (entry != null && _original == null) _prefill(entry);
      }, fireImmediately: true);
      ref.listenManual(transactionTagsProvider(id), (_, next) {
        final tags = next.value;
        if (tags != null && !_tagsLoaded) {
          setState(() {
            _tagsLoaded = true;
            _selectedTagIds
              ..clear()
              ..addAll(tags.map((t) => t.id));
          });
        }
      }, fireImmediately: true);
    } else {
      // A preset or prefill requested before this tab was first built.
      final preset = ref.read(addExpensePresetProvider);
      if (preset != null) {
        _type = preset;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.read(addExpensePresetProvider.notifier).clear();
        });
      }
      final prefill = ref.read(addExpensePrefillProvider);
      if (prefill != null) {
        _applyPrefill(prefill, fromInit: true);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) ref.read(addExpensePrefillProvider.notifier).clear();
        });
      }
    }
  }

  @override
  void dispose() {
    _amountController.dispose();
    _noteController.dispose();
    _merchantController.dispose();
    super.dispose();
  }

  // ── State helpers ─────────────────────────────────────────────────────

  static CategoryKind _kindOf(TransactionType type) =>
      type == TransactionType.income
      ? CategoryKind.income
      : CategoryKind.expense;

  /// The selected category if it fits the current type.
  Category? get _activeCategory {
    final category = _category;
    if (_isTransfer || category == null) return null;
    return category.kind == _kindOf(_type) ? category : null;
  }

  /// Resolves [_activeCategory] or looks up [_pendingCategoryId] in
  /// [categories].
  Category? _resolvedCategory(List<Category> categories) {
    final active = _activeCategory;
    if (active != null) return active;
    final pendingId = _pendingCategoryId;
    if (_isTransfer || pendingId == null) return null;
    for (final category in categories) {
      if (category.id == pendingId) return category;
    }
    return null;
  }

  void _applyPrefill(AddExpensePrefill prefill, {bool fromInit = false}) {
    void mutate() {
      if (prefill.type != null) {
        _type = prefill.type!;
        if (!_isTransfer && _category?.kind != _kindOf(_type)) {
          _category = null;
        }
      }
      if (prefill.amountMinor != null) {
        final money = ref.read(moneyFormatterProvider);
        _amountController.text = money.formatPlain(prefill.amountMinor!);
      }
      if (prefill.categoryId != null && !_isTransfer) {
        final categories =
            ref.read(categoriesProvider(_kindOf(_type))).value ??
            const <Category>[];
        Category? match;
        for (final category in categories) {
          if (category.id == prefill.categoryId) {
            match = category;
            break;
          }
        }
        _category = match;
        _pendingCategoryId = match == null ? prefill.categoryId : null;
      }
      if (prefill.accountId != null) {
        _accountId = prefill.accountId;
      }
      if (prefill.transferAccountId != null) {
        _toAccountId = prefill.transferAccountId;
      }
      if (prefill.merchant != null) {
        _merchantController.text = prefill.merchant!;
      }
      if (prefill.note != null) {
        _noteController.text = prefill.note!;
      }
      if (prefill.initialReceipt != null) {
        _pendingReceipts.add(prefill.initialReceipt!);
      }
    }

    if (fromInit) {
      mutate();
    } else {
      setState(mutate);
    }

    if (prefill.openReceiptPicker) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_openReceiptSourceSheet());
      });
    }
  }

  Future<void> _openReceiptSourceSheet() async {
    final origin = await showReceiptSourceSheet(context);
    if (origin == null || !mounted) return;
    ref.read(hapticsProvider).selection();
    try {
      final picked = await ref.read(imageGatewayProvider).pick(origin);
      if (picked != null && mounted) {
        setState(() => _pendingReceipts.add(picked));
      }
    } on ImageTooLargeException {
      if (mounted) _showError('Photo is too large (2 MB max).');
    }
  }

  /// The day in effect; [today] is the value of `todayProvider`.
  DateTime _selectedDate(String today) => _pickedDate ?? LocalDate.parse(today);

  /// The (source) account in effect: the user's choice or the default one.
  String? _effectiveAccountId(List<Account> accounts) {
    if (_accountId != null) return _accountId;
    if (accounts.isEmpty) return null;
    return accounts
        .firstWhere((a) => a.isDefault, orElse: () => accounts.first)
        .id;
  }

  String? _accountName(String? id, List<Account> accounts) {
    if (id == null) return null;
    for (final account in accounts) {
      if (account.id == id) return account.name;
    }
    // An archived account of the transaction being edited.
    final original = _original;
    if (original != null) {
      if (original.accountId == id) return original.accountName;
      if (original.transferAccountId == id) return original.transferAccountName;
    }
    return null;
  }

  void _prefill(TransactionEntry entry) {
    final money = ref.read(moneyFormatterProvider);
    final categoryId = entry.categoryId;
    setState(() {
      _original = entry;
      _type = entry.type;
      _amountController.text = money.formatPlain(entry.amountMinor);
      _merchantController.text = entry.merchant ?? '';
      _noteController.text = entry.note ?? '';
      _accountId = entry.accountId;
      _toAccountId = entry.transferAccountId;
      _pickedDate = LocalDate.parse(entry.localDate);
      _category = categoryId == null
          ? null
          : Category(
              id: categoryId,
              kind: _kindOf(entry.type),
              name: entry.categoryName ?? '',
              iconKey: entry.iconKey ?? '',
              colorArgb: entry.color.toARGB32(),
              isSystem: false,
              isArchived: false,
            );
    });
  }

  void _setType(TransactionType type, {bool haptic = false}) {
    if (type == _type) return;
    if (haptic) ref.read(hapticsProvider).selection();
    setState(() {
      _type = type;
      _pendingCategoryId = null;
      // A category of the other kind cannot be used for this type.
      if (!_isTransfer && _category?.kind != _kindOf(type)) _category = null;
    });
  }

  void _resetForm({bool keepType = false}) {
    _formKey.currentState?.reset();
    _amountController.clear();
    _noteController.clear();
    _merchantController.clear();
    setState(() {
      if (!keepType) _type = TransactionType.expense;
      _category = null;
      _pendingCategoryId = null;
      _accountId = null;
      _toAccountId = null;
      _pickedDate = null;
      _selectedTagIds.clear();
      _pendingReceipts.clear();
      _isRecurring = false;
      _repeatFrequency = Frequency.monthly;
      _repeatInterval = 1;
      _repeatEndDate = null;
      _repeatRemindDays = null;
    });
  }

  /// Leaves the edit page.
  void _close() {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRoutes.homeScreen);
    }
  }

  /// The picked day with a time of day: the original time when the day of
  /// an edited transaction is unchanged, the current time for today, and
  /// noon for any other day.
  DateTime _occurredAt(DateTime day) {
    final original = _original?.occurredAt;
    if (original != null && LocalDate.of(original) == LocalDate.of(day)) {
      return original;
    }
    final now = clock.now();
    if (LocalDate.of(now) == LocalDate.of(day)) {
      return DateTime(
        day.year,
        day.month,
        day.day,
        now.hour,
        now.minute,
        now.second,
      );
    }
    return DateTime(day.year, day.month, day.day, 12);
  }

  SnackBar _snackBar(AppColors colors, String message, {bool isError = false}) {
    return SnackBar(
      content: Text(
        message,
        style: AppFonts.ibmPlexSans(
          fontSize: 13,
          color: isError ? colors.onBrand : null,
        ),
      ),
      backgroundColor: isError ? colors.danger : null,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  void _showError(String message) {
    final colors = context.colors;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(_snackBar(colors, message, isError: true));
  }

  // ── Actions ───────────────────────────────────────────────────────────

  Future<void> _selectDate() async {
    final today = LocalDate.parse(ref.read(todayProvider));
    final current = _pickedDate ?? today;
    final earliest = DateTime(2020);
    final colors = context.colors;
    final picked = await showDatePicker(
      context: context,
      initialDate: current.isAfter(today) ? today : current,
      firstDate: current.isBefore(earliest) ? current : earliest,
      lastDate: today,
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: colors.brand),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      final pickedIso = LocalDate.of(picked);
      setState(() {
        _pickedDate = picked;
        if (_repeatEndDate != null &&
            _repeatEndDate!.compareTo(pickedIso) < 0) {
          _repeatEndDate = null;
        }
      });
    }
  }

  Future<void> _selectRepeatEndDate() async {
    final startDate = _selectedDate(ref.read(todayProvider));
    final current = _repeatEndDate == null
        ? startDate
        : LocalDate.parse(_repeatEndDate!);
    final initial = current.isBefore(startDate) ? startDate : current;
    final colors = context.colors;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: startDate,
      lastDate: DateTime(2100),
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(
            context,
          ).colorScheme.copyWith(primary: colors.brand),
        ),
        child: child!,
      ),
    );
    if (picked != null && mounted) {
      ref.read(hapticsProvider).selection();
      setState(() => _repeatEndDate = LocalDate.of(picked));
    }
  }

  Future<void> _saveAsFavourite() async {
    final money = ref.read(moneyFormatterProvider);
    final accounts = ref.read(accountsProvider).value ?? const <Account>[];
    final categories = _isTransfer
        ? const <Category>[]
        : (ref.read(categoriesProvider(_kindOf(_type))).value ??
              const <Category>[]);
    final resolvedCategory = _resolvedCategory(categories);
    final accountId = _effectiveAccountId(accounts);
    final toAccountId = _isTransfer ? _toAccountId : null;

    var suggested = _merchantController.text.trim();
    if (suggested.isEmpty) {
      suggested = resolvedCategory?.name ?? '';
    }
    if (suggested.isEmpty && _isTransfer) {
      final from = _accountName(accountId, accounts);
      final to = _accountName(toAccountId, accounts);
      suggested = from != null && to != null ? '$from → $to' : 'Transfer';
    }
    if (suggested.length > 30) {
      suggested = suggested.substring(0, 30);
    }

    final parsedAmount = MoneyParser.tryParse(
      _amountController.text,
      decimalDigits: money.currency.decimalDigits,
    );
    final amountMinor = (parsedAmount != null && parsedAmount > 0)
        ? parsedAmount
        : null;
    final merchant = _isTransfer
        ? null
        : _cleanOrNull(_merchantController.text);
    final note = _cleanOrNull(_noteController.text);

    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _SaveFavouriteDialog(
        initialName: suggested,
        onSave: (name) => ref
            .read(templateRepositoryProvider)
            .create(
              TemplateDraft(
                name: name,
                type: _type,
                amountMinor: amountMinor,
                accountId: accountId,
                transferAccountId: toAccountId,
                categoryId: _isTransfer ? null : resolvedCategory?.id,
                merchant: merchant,
                note: note,
              ),
            ),
      ),
    );
    if (saved != true || !mounted) return;
    ref.read(hapticsProvider).success();
    final colors = context.colors;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(_snackBar(colors, 'Saved to favourites'));
  }

  static String? _cleanOrNull(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  Future<void> _pickAccount({required bool destination}) async {
    final colors = context.colors;
    final accounts = ref.read(accountsProvider).value ?? const <Account>[];
    final fromId = _effectiveAccountId(accounts);
    final picked = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _AccountPickerSheet(
        title: destination
            ? 'To account'
            : (_isTransfer ? 'From account' : 'Account'),
        // The two sides of a transfer must differ.
        accounts: destination
            ? accounts.where((a) => a.id != fromId).toList()
            : accounts,
        selectedId: destination ? _toAccountId : fromId,
        money: ref.read(moneyFormatterProvider),
      ),
    );
    if (picked == null || !mounted) return;
    ref.read(hapticsProvider).selection();
    setState(() {
      if (destination) {
        _toAccountId = picked;
      } else {
        _accountId = picked;
        if (_toAccountId == picked) _toAccountId = null;
      }
    });
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final money = ref.read(moneyFormatterProvider);
    final amountMinor = MoneyParser.tryParse(
      _amountController.text,
      decimalDigits: money.currency.decimalDigits,
    );
    if (amountMinor == null || amountMinor <= 0) return;

    final type = _type;
    final categories = _isTransfer
        ? const <Category>[]
        : (ref.read(categoriesProvider(_kindOf(type))).value ??
              const <Category>[]);
    final category = _resolvedCategory(categories);
    if (!_isTransfer && category == null) {
      _showError('Please select a category');
      return;
    }
    final accounts = ref.read(accountsProvider).value ?? const <Account>[];
    final accountId = _effectiveAccountId(accounts);
    if (accountId == null) {
      _showError('Please select an account');
      return;
    }
    final toAccountId = _isTransfer ? _toAccountId : null;
    if (_isTransfer) {
      if (toAccountId == null) {
        _showError('Please select the account to transfer to');
        return;
      }
      if (toAccountId == accountId) {
        _showError('Choose two different accounts for a transfer.');
        return;
      }
    }

    final today = ref.read(todayProvider);
    final occurredAt = _occurredAt(_selectedDate(today));
    final draft = TransactionDraft(
      type: type,
      amountMinor: amountMinor,
      accountId: accountId,
      transferAccountId: toAccountId,
      categoryId: category?.id,
      merchant: _isTransfer ? null : _merchantController.text.trim(),
      note: _noteController.text.trim(),
      occurredAt: occurredAt,
    );
    final summary = _isTransfer
        ? '${money.format(amountMinor)} from '
              '${_accountName(accountId, accounts) ?? 'account'} to '
              '${_accountName(toAccountId, accounts) ?? 'account'} '
              'has been logged.'
        : '${money.format(amountMinor)} in ${category?.label ?? ''} '
              'has been logged.';

    final colors = context.colors;
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(transactionRepositoryProvider);
    final pendingReceipts = List<PickedImage>.of(_pendingReceipts);
    final selectedTags = _selectedTagIds.toList(growable: false);
    final id = widget.transactionId;

    setState(() => _isSubmitting = true);

    if (id == null && _isRecurring) {
      final startDate = LocalDate.of(occurredAt);
      final recurringRepository = ref.read(recurringRepositoryProvider);
      final scheduler = ref.read(reminderSchedulerProvider);
      final ruleResult = await recurringRepository.create(
        RecurringDraft(
          type: type,
          amountMinor: amountMinor,
          accountId: accountId,
          transferAccountId: toAccountId,
          categoryId: category?.id,
          merchant: _isTransfer ? null : _cleanOrNull(_merchantController.text),
          note: _cleanOrNull(_noteController.text),
          frequency: _repeatFrequency,
          interval: _repeatInterval,
          startDate: startDate,
          endDate: _repeatEndDate,
          remindDaysBefore: _repeatRemindDays,
        ),
      );
      final ruleFailure = ruleResult.failureOrNull;
      if (ruleFailure != null) {
        if (!mounted) return;
        setState(() => _isSubmitting = false);
        _showError(ruleFailure.message);
        return;
      }
      final ruleId = ruleResult.valueOrNull!;
      if (startDate.compareTo(today) <= 0) {
        await recurringRepository.materializeDue(today);
        if (selectedTags.isNotEmpty || pendingReceipts.isNotEmpty) {
          final dayRows = await repository
              .watch(
                filter: TransactionFilter(
                  fromDate: startDate,
                  toDate: startDate,
                ),
                limit: 50,
              )
              .first;
          String? materializedId;
          for (final row in dayRows) {
            if (row.recurringId == ruleId) {
              materializedId = row.id;
              break;
            }
          }
          if (materializedId != null) {
            await _persistExtras(
              transactionId: materializedId,
              tagIds: selectedTags,
              receipts: pendingReceipts,
              saveTagsWhenEmpty: false,
            );
          }
        }
      }
      unawaited(scheduler.reschedule());
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ref.read(hapticsProvider).success();
      _showSuccessDialog(type, summary);
      return;
    }

    final Failure? failure;
    String? savedId = id;
    if (id == null) {
      final created = await repository.create(draft);
      failure = created.failureOrNull;
      savedId = created.valueOrNull;
    } else {
      failure = (await repository.update(id, draft)).failureOrNull;
    }

    if (failure != null) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      _showError(failure.message);
      return;
    }

    if (savedId != null) {
      await _persistExtras(
        transactionId: savedId,
        tagIds: selectedTags,
        receipts: pendingReceipts,
        saveTagsWhenEmpty: id != null,
      );
    }

    if (!mounted) return;
    setState(() => _isSubmitting = false);
    ref.read(hapticsProvider).success();
    if (id == null) {
      _showSuccessDialog(type, summary);
    } else {
      ref.invalidate(transactionByIdProvider(id));
      ref.invalidate(transactionTagsProvider(id));
      _close();
      messenger.showSnackBar(_snackBar(colors, 'Transaction updated'));
    }
  }

  Future<void> _persistExtras({
    required String transactionId,
    required List<String> tagIds,
    required List<PickedImage> receipts,
    required bool saveTagsWhenEmpty,
  }) async {
    if (saveTagsWhenEmpty || tagIds.isNotEmpty) {
      final tagResult = await ref
          .read(tagRepositoryProvider)
          .setTagsFor(transactionId, tagIds);
      final tagFailure = tagResult.failureOrNull;
      if (tagFailure != null && mounted) {
        _showError(tagFailure.message);
      }
    }
    for (final img in receipts) {
      final attachmentResult = await ref
          .read(attachmentRepositoryProvider)
          .add(transactionId, img.bytes, img.mimeType);
      final attachmentFailure = attachmentResult.failureOrNull;
      if (attachmentFailure != null && mounted) {
        _showError(attachmentFailure.message);
      }
    }
  }

  Future<void> _confirmDelete() async {
    final id = widget.transactionId;
    if (id == null) return;
    // Captured now: both are used after this page has been popped.
    final colors = context.colors;
    final messenger = ScaffoldMessenger.of(context);
    final repository = ref.read(transactionRepositoryProvider);

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        final dialogColors = dialogContext.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete transaction?',
            style: AppFonts.ibmPlexSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: dialogColors.textPrimary,
            ),
          ),
          content: Text(
            'It will be removed from your balance, budgets and reports.',
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              color: dialogColors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(
                'Cancel',
                style: AppFonts.ibmPlexSans(
                  fontWeight: FontWeight.w600,
                  color: dialogColors.brand,
                ),
              ),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: dialogColors.danger,
                foregroundColor: dialogColors.onBrand,
              ),
              child: Text(
                'Delete',
                style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    ref.read(hapticsProvider).warning();

    final failure = (await repository.delete(id)).failureOrNull;
    if (!mounted) return;
    if (failure != null) {
      _showError(failure.message);
      return;
    }
    _close();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          'Transaction deleted',
          style: AppFonts.ibmPlexSans(fontSize: 13),
        ),
        behavior: SnackBarBehavior.floating,
        persist: false,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () async {
            final undoFailure = (await repository.restore(id)).failureOrNull;
            if (undoFailure != null) {
              messenger.showSnackBar(
                _snackBar(colors, undoFailure.message, isError: true),
              );
            }
          },
        ),
      ),
    );
  }

  void _showSuccessDialog(TransactionType type, String summary) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) {
        final dialogColors = dialogContext.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: dialogColors.successContainer,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_rounded,
                  color: dialogColors.success,
                  size: 32,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${type.label} Added!',
                style: AppFonts.ibmPlexSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: dialogColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                summary,
                textAlign: TextAlign.center,
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  color: dialogColors.textSecondary,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                if (mounted) _resetForm(keepType: true);
              },
              child: Text(
                'Add Another',
                style: AppFonts.ibmPlexSans(
                  fontWeight: FontWeight.w600,
                  color: dialogColors.brand,
                ),
              ),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                if (!mounted) return;
                _resetForm();
                context.go(AppRoutes.homeScreen);
              },
              style: FilledButton.styleFrom(
                backgroundColor: dialogColors.brandStrong,
                foregroundColor: dialogColors.onBrand,
              ),
              child: Text(
                'Done',
                style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w600),
              ),
            ),
          ],
        );
      },
    );
  }

  // ── Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    final id = widget.transactionId;

    if (id == null) {
      ref.listen<TransactionType?>(addExpensePresetProvider, (_, next) {
        if (next == null) return;
        _setType(next);
        ref.read(addExpensePresetProvider.notifier).clear();
      });
      ref.listen<AddExpensePrefill?>(addExpensePrefillProvider, (_, next) {
        if (next == null) return;
        _applyPrefill(next);
        ref.read(addExpensePrefillProvider.notifier).clear();
      });
    }

    Widget? pending;
    if (id != null) {
      final entry = ref.watch(transactionByIdProvider(id));
      if (_original == null) {
        pending = entry.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: Text(
              'Could not load this transaction',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.textSecondary,
              ),
            ),
          ),
          data: (value) => value == null
              ? const EmptyStateWidget(
                  icon: Icons.receipt_long_outlined,
                  title: 'Transaction not found',
                  description: 'It may have been deleted.',
                )
              : const Center(child: CircularProgressIndicator()),
        );
      }
    }

    final bottomPad = _isEdit
        ? 32.0
        : AppNavigation.bottomClearance(context) + 16;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBarWidget(
        title: _isEdit ? 'Edit Transaction' : 'Add ${_type.label}',
        leading: _isEdit
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                tooltip: 'Back',
                onPressed: _close,
                color: colors.textPrimary,
              )
            : null,
        actions: [
          if (!_isEdit || pending == null)
            IconButton(
              key: const Key('add_save_favourite'),
              icon: const Icon(Icons.star_border_rounded),
              tooltip: 'Save as favourite',
              onPressed: _isSubmitting ? null : _saveAsFavourite,
              color: colors.textPrimary,
            ),
          if (!_isEdit)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              tooltip: 'Clear',
              onPressed: _resetForm,
              color: colors.textPrimary,
            )
          else if (pending == null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Delete',
              onPressed: _isSubmitting ? null : _confirmDelete,
              color: colors.textPrimary,
            ),
        ],
      ),
      body: SafeArea(
        bottom: _isEdit,
        child:
            pending ??
            (_isTablet
                ? Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: _buildForm(
                        theme,
                        colors,
                        EdgeInsets.fromLTRB(0, 8, 0, bottomPad),
                      ),
                    ),
                  )
                : _buildForm(
                    theme,
                    colors,
                    EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
                  )),
      ),
    );
  }

  /// The form, shared by the phone and tablet layouts.
  Widget _buildForm(ThemeData theme, AppColors colors, EdgeInsets padding) {
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final accountId = _effectiveAccountId(accounts);

    return Form(
      key: _formKey,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            StaggeredItem(
              index: 0,
              child: _TypeSelector(
                selected: _type,
                onSelected: (type) => _setType(type, haptic: true),
              ),
            ),
            const SizedBox(height: 16),
            StaggeredItem(
              index: 1,
              child: AmountInputWidget(controller: _amountController),
            ),
            const SizedBox(height: 24),
            if (!_isTransfer) ...[
              StaggeredItem(
                index: 2,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildSectionLabel(colors, 'Category'),
                    const SizedBox(height: 10),
                    _buildCategories(theme, colors),
                  ],
                ),
              ),
              const SizedBox(height: 24),
            ],
            StaggeredItem(
              index: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionLabel(colors, 'Details'),
                  const SizedBox(height: 10),
                  ExpenseFormFieldsWidget(
                    type: _type,
                    merchantController: _merchantController,
                    noteController: _noteController,
                    selectedDate: _selectedDate(ref.watch(todayProvider)),
                    onDateTap: _selectDate,
                    accountName: _accountName(accountId, accounts),
                    onAccountTap: () => _pickAccount(destination: false),
                    toAccountName: _accountName(_toAccountId, accounts),
                    onToAccountTap: () => _pickAccount(destination: true),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            StaggeredItem(
              index: 4,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionLabel(colors, 'Tags'),
                  const SizedBox(height: 10),
                  TagsPickerWidget(
                    selectedTagIds: _selectedTagIds,
                    onToggle: (tagId) => setState(() {
                      if (!_selectedTagIds.remove(tagId)) {
                        _selectedTagIds.add(tagId);
                      }
                    }),
                    onTagCreated: (tagId) =>
                        setState(() => _selectedTagIds.add(tagId)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            StaggeredItem(
              index: 5,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildSectionLabel(colors, 'Receipt'),
                  const SizedBox(height: 10),
                  ReceiptPickerWidget(
                    transactionId: widget.transactionId,
                    pendingReceipts: _pendingReceipts,
                    onAddPending: (image) =>
                        setState(() => _pendingReceipts.add(image)),
                    onRemovePending: (index) =>
                        setState(() => _pendingReceipts.removeAt(index)),
                    onError: _showError,
                  ),
                ],
              ),
            ),
            if (!_isEdit) ...[
              const SizedBox(height: 20),
              StaggeredItem(
                index: 6,
                child: RepeatSectionWidget(
                  enabled: _isRecurring,
                  onEnabledChanged: (value) =>
                      setState(() => _isRecurring = value),
                  frequency: _repeatFrequency,
                  onFrequencyChanged: (value) =>
                      setState(() => _repeatFrequency = value),
                  interval: _repeatInterval,
                  onIntervalChanged: (value) =>
                      setState(() => _repeatInterval = value),
                  endDate: _repeatEndDate,
                  onPickEndDate: _selectRepeatEndDate,
                  onClearEndDate: () => setState(() => _repeatEndDate = null),
                  remindDaysBefore: _repeatRemindDays,
                  onRemindDaysChanged: (value) =>
                      setState(() => _repeatRemindDays = value),
                ),
              ),
            ],
            const SizedBox(height: 28),
            StaggeredItem(index: 7, child: _buildSubmitButton(colors)),
          ],
        ),
      ),
    );
  }

  Widget _buildCategories(ThemeData theme, AppColors colors) {
    final kind = _kindOf(_type);
    return ref
        .watch(categoriesProvider(kind))
        .when(
          loading: () => const SizedBox(
            height: 96,
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (_, _) => Text(
            'Could not load categories',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.textSecondary,
            ),
          ),
          data: (categories) {
            final selected = _resolvedCategory(categories);
            // Keep an archived category of an edited transaction selectable.
            final items = [
              ...categories,
              if (selected != null &&
                  !categories.any((c) => c.id == selected.id))
                selected,
            ];
            if (items.isEmpty) {
              return Text(
                'No categories available',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                ),
              );
            }
            return CategoryGridWidget(
              categories: items,
              selectedCategoryId: selected?.id,
              onCategorySelected: (category) {
                ref.read(hapticsProvider).selection();
                setState(() {
                  _category = category;
                  _pendingCategoryId = null;
                });
              },
            );
          },
        );
  }

  Widget _buildSectionLabel(AppColors colors, String label) {
    return Text(
      label,
      style: AppFonts.ibmPlexSans(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: colors.textSecondary,
        letterSpacing: 0.5,
      ),
    );
  }

  Widget _buildSubmitButton(AppColors colors) {
    final motion = AppMotion.of(context);
    return SizedBox(
      width: double.infinity,
      height: 54,
      child: FilledButton(
        onPressed: _isSubmitting ? null : _submit,
        style: FilledButton.styleFrom(
          backgroundColor: colors.brandStrong,
          foregroundColor: colors.onBrand,
          disabledBackgroundColor: colors.brandStrong.withValues(alpha: 0.6),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
        ),
        child: AnimatedSwitcher(
          duration: motion.short,
          child: _isSubmitting
              ? SizedBox(
                  key: const ValueKey('loading'),
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: colors.onBrand,
                  ),
                )
              : Text(
                  key: const ValueKey('label'),
                  _isEdit ? 'Save Changes' : 'Add ${_type.label}',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: colors.onBrand,
                  ),
                ),
        ),
      ),
    );
  }
}

/// Dialog prompting for a favourite template name.
class _SaveFavouriteDialog extends StatefulWidget {
  const _SaveFavouriteDialog({required this.initialName, required this.onSave});

  final String initialName;
  final Future<Result<String>> Function(String name) onSave;

  @override
  State<_SaveFavouriteDialog> createState() => _SaveFavouriteDialogState();
}

class _SaveFavouriteDialogState extends State<_SaveFavouriteDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _error;
  bool _saving = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _controller.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Enter a name for this favourite.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    final result = await widget.onSave(name);
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      setState(() {
        _saving = false;
        _error = failure.message;
      });
      return;
    }
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Save as favourite',
        style: AppFonts.ibmPlexSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: colors.textPrimary,
        ),
      ),
      content: TextField(
        key: const Key('favourite_name_field'),
        controller: _controller,
        autofocus: true,
        inputFormatters: [LengthLimitingTextInputFormatter(30)],
        textInputAction: TextInputAction.done,
        onSubmitted: (_) => _saving ? null : _submit(),
        style: AppFonts.ibmPlexSans(fontSize: 14, color: colors.textPrimary),
        decoration: InputDecoration(
          labelText: 'Favourite name',
          hintText: 'e.g. Morning coffee',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: Text(
            'Cancel',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
            ),
          ),
        ),
        FilledButton(
          key: const Key('favourite_save_btn'),
          onPressed: _saving ? null : _submit,
          style: FilledButton.styleFrom(
            backgroundColor: colors.brandStrong,
            foregroundColor: colors.onBrand,
          ),
          child: Text(
            'Save',
            style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}

/// Expense / Income / Transfer switch.
class _TypeSelector extends StatelessWidget {
  const _TypeSelector({required this.selected, required this.onSelected});

  final TransactionType selected;
  final ValueChanged<TransactionType> onSelected;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.outlineMuted),
      ),
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final type in TransactionType.values)
            Expanded(
              child: GestureDetector(
                key: Key('type_${type.name}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(type),
                child: AnimatedContainer(
                  duration: motion.short,
                  curve: AppMotion.standard,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: type == selected
                        ? colors.surfaceRaised
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(10),
                    boxShadow: type == selected
                        ? [
                            BoxShadow(
                              color: colors.shadow.withValues(alpha: 0.12),
                              blurRadius: 8,
                              offset: const Offset(0, 2),
                            ),
                          ]
                        : null,
                  ),
                  child: Text(
                    type.label,
                    textAlign: TextAlign.center,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      fontWeight: type == selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: type == selected
                          ? colors.brand
                          : colors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Bottom sheet listing [accounts]; pops with the id of the tapped one.
class _AccountPickerSheet extends StatelessWidget {
  const _AccountPickerSheet({
    required this.title,
    required this.accounts,
    required this.selectedId,
    required this.money,
  });

  final String title;
  final List<Account> accounts;
  final String? selectedId;
  final MoneyFormatter money;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = context.colors;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                title,
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.textPrimary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            if (accounts.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'No other account available',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.textSecondary,
                  ),
                ),
              )
            else
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final account in accounts)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: colors.brandContainer.withValues(alpha: 0.6),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 20,
                            color: colors.brand,
                          ),
                        ),
                        title: Text(
                          account.name,
                          style: AppFonts.ibmPlexSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: colors.textPrimary,
                          ),
                        ),
                        subtitle: Text(
                          '${account.type.label} · '
                          '${money.format(account.balanceMinor)}',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                        ),
                        trailing: account.id == selectedId
                            ? Icon(Icons.check_rounded, color: colors.brand)
                            : null,
                        onTap: () => Navigator.of(context).pop(account.id),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
