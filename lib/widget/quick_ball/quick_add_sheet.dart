import 'dart:async';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/categories/application/category_providers.dart';
import 'package:expensetracker/features/categories/domain/category.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_preset.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Opens the floating Quick Add modal sheet above the tab bar.
///
/// The sheet offers a compact numeric keypad, an Expense/Income toggle, the
/// eight most-used categories, an account picker and a "More details" hand-off
/// to the full Add screen.
Future<void> showQuickAddSheet(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => QuickAddSheet(router: router),
  );
}

/// Fast-entry transaction sheet opened by tapping the Quick Ball.
class QuickAddSheet extends ConsumerStatefulWidget {
  /// Creates the Quick Add sheet.
  ///
  /// [router] is captured from the caller so "More details" can navigate after
  /// popping the root-navigator modal route.
  const QuickAddSheet({this.router, super.key});

  /// Router used to open the full Add screen when "More details" is tapped.
  final GoRouter? router;

  @override
  ConsumerState<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends ConsumerState<QuickAddSheet> {
  static const int _maxWholeDigits = 9;

  TransactionType _type = TransactionType.expense;
  String _raw = '';
  String? _selectedCategoryId;
  String? _selectedAccountId;
  String? _errorText;
  bool _saving = false;
  bool _saved = false;
  Timer? _closeTimer;

  CategoryKind get _kind => _type == TransactionType.income
      ? CategoryKind.income
      : CategoryKind.expense;

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  void _setType(TransactionType next) {
    if (_type == next || _saving || _saved) return;
    ref.read(hapticsProvider).selection();
    setState(() {
      _type = next;
      _selectedCategoryId = null;
      _errorText = null;
    });
  }

  void _onDigit(String digit, int decimalDigits) {
    if (_saving || _saved) return;
    ref.read(hapticsProvider).selection();

    String next = _raw;
    if (next.contains('.')) {
      final fraction = next.split('.')[1];
      if (fraction.length >= decimalDigits) return;
      next = '$next$digit';
    } else {
      if (next == '0') {
        next = digit;
      } else {
        if (next.length >= _maxWholeDigits) return;
        next = '$next$digit';
      }
    }
    setState(() {
      _raw = next;
      _errorText = null;
    });
  }

  void _onDot(int decimalDigits) {
    if (_saving || _saved || decimalDigits == 0) return;
    if (_raw.contains('.')) return;
    ref.read(hapticsProvider).selection();
    setState(() {
      _raw = _raw.isEmpty ? '0.' : '$_raw.';
      _errorText = null;
    });
  }

  void _onBackspace() {
    if (_saving || _saved || _raw.isEmpty) return;
    ref.read(hapticsProvider).selection();
    setState(() {
      _raw = _raw.substring(0, _raw.length - 1);
      _errorText = null;
    });
  }

  void _onClearAll() {
    if (_saving || _saved || _raw.isEmpty) return;
    ref.read(hapticsProvider).light();
    setState(() {
      _raw = '';
      _errorText = null;
    });
  }

  List<Category> _resolvedCategories() {
    final top = ref.watch(topCategoriesProvider(_kind)).value;
    if (top != null && top.isNotEmpty) return top.take(8).toList();
    final all = ref.watch(categoriesProvider(_kind)).value;
    if (all != null && all.isNotEmpty) return all.take(8).toList();
    return const [];
  }

  Category? _effectiveCategory(List<Category> categories) {
    if (categories.isEmpty) return null;
    final id = _selectedCategoryId;
    if (id != null) {
      for (final category in categories) {
        if (category.id == id) return category;
      }
    }
    return categories.first;
  }

  Account? _effectiveAccount(List<Account> accounts) {
    if (accounts.isEmpty) return null;
    final id = _selectedAccountId;
    if (id != null) {
      for (final account in accounts) {
        if (account.id == id) return account;
      }
    }
    return accounts.firstWhere(
      (account) => account.isDefault,
      orElse: () => accounts.first,
    );
  }

  Future<void> _pickAccount(
    List<Account> accounts,
    Account? selected,
    MoneyFormatter money,
  ) async {
    if (accounts.length <= 1 || _saving || _saved) return;
    ref.read(hapticsProvider).selection();
    final colors = context.colors;
    final chosen = await showModalBottomSheet<String>(
      context: context,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Material(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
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
                const SizedBox(height: 16),
                Text(
                  'Account',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                for (final account in accounts)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    leading: Icon(
                      Icons.account_balance_wallet_outlined,
                      color: account.id == selected?.id
                          ? colors.brand
                          : colors.textSecondary,
                    ),
                    title: Text(
                      account.name,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: account.id == selected?.id
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: colors.textPrimary,
                      ),
                    ),
                    subtitle: Text(
                      money.format(account.balanceMinor),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                    trailing: account.id == selected?.id
                        ? Icon(Icons.check_rounded, color: colors.brand)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(account.id),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen != null && mounted) {
      ref.read(hapticsProvider).selection();
      setState(() => _selectedAccountId = chosen);
    }
  }

  void _openMoreDetails(
    Currency currency,
    Category? category,
    Account? account,
  ) {
    if (_saving || _saved) return;
    ref.read(hapticsProvider).selection();
    final parsed = MoneyParser.tryParse(
      _raw,
      decimalDigits: currency.decimalDigits,
    );
    final amountMinor = (parsed != null && parsed > 0) ? parsed : null;
    ref
        .read(addExpensePrefillProvider.notifier)
        .request(
          AddExpensePrefill(
            type: _type,
            amountMinor: amountMinor,
            categoryId: category?.id,
            accountId: account?.id,
          ),
        );
    final router = widget.router ?? GoRouter.maybeOf(context);
    Navigator.of(context).pop();
    router?.go(AppRoutes.addExpenseScreen);
  }

  Future<void> _save(
    Currency currency,
    Category? category,
    Account? account,
  ) async {
    if (_saving || _saved) return;
    final amountMinor = MoneyParser.tryParse(
      _raw,
      decimalDigits: currency.decimalDigits,
    );
    if (amountMinor == null || amountMinor <= 0) {
      ref.read(hapticsProvider).warning();
      setState(() => _errorText = 'Enter an amount greater than zero.');
      return;
    }
    if (category == null) {
      ref.read(hapticsProvider).warning();
      setState(() => _errorText = 'Please select a category.');
      return;
    }
    if (account == null) {
      ref.read(hapticsProvider).warning();
      setState(() => _errorText = 'Please select an account.');
      return;
    }

    setState(() {
      _saving = true;
      _errorText = null;
    });

    final result = await ref
        .read(transactionRepositoryProvider)
        .create(
          TransactionDraft(
            type: _type,
            amountMinor: amountMinor,
            accountId: account.id,
            categoryId: category.id,
            occurredAt: clock.now(),
          ),
        );

    if (!mounted) return;
    if (result.failureOrNull case final failure?) {
      ref.read(hapticsProvider).warning();
      setState(() {
        _saving = false;
        _errorText = failure.message;
      });
      return;
    }

    ref.read(hapticsProvider).success();
    final motion = AppMotion.of(context);
    setState(() {
      _saving = false;
      _saved = true;
    });

    if (!motion.enabled) {
      Navigator.of(context).pop();
      return;
    }
    _closeTimer?.cancel();
    _closeTimer = Timer(const Duration(milliseconds: 300), () {
      if (mounted) Navigator.of(context).pop();
    });
  }

  /// Formats the live keypad text with grouping commas without ever masking
  /// digits, even when privacy mode is active.
  static String _formatDisplay(String raw, Currency currency) {
    if (raw.isEmpty) {
      if (currency.decimalDigits == 0) return '${currency.symbol}0';
      return '${currency.symbol}0.${'0' * currency.decimalDigits}';
    }
    final hasDot = raw.contains('.');
    final parts = raw.split('.');
    final wholeDigits = parts[0].isEmpty ? '0' : parts[0];
    final grouped = _groupThousands(wholeDigits);
    if (!hasDot) return '${currency.symbol}$grouped';
    return '${currency.symbol}$grouped.${parts[1]}';
  }

  static String _groupThousands(String digits) {
    if (digits.length <= 3) return digits;
    final buffer = StringBuffer();
    final leading = digits.length % 3;
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (i - leading) % 3 == 0) {
        buffer.write(',');
      }
      buffer.write(digits[i]);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final money = ref.watch(moneyFormatterProvider);
    final currency = money.currency;
    final categories = _resolvedCategories();
    final selectedCategory = _effectiveCategory(categories);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final selectedAccount = _effectiveAccount(accounts);
    final amountDisplay = _formatDisplay(_raw, currency);
    final hasInput = _raw.isNotEmpty;

    return Material(
      color: colors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: colors.outline,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 14),

              // Top row: Expense / Income pill + More details
              Row(
                children: [
                  _TypeTogglePill(selected: _type, onChanged: _setType),
                  const Spacer(),
                  TextButton(
                    key: const Key('quick_add_more_details'),
                    onPressed: () => _openMoreDetails(
                      currency,
                      selectedCategory,
                      selectedAccount,
                    ),
                    style: TextButton.styleFrom(
                      foregroundColor: colors.brand,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    child: Text(
                      'More details',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Big amount readout (never masked while typing)
              SizedBox(
                height: 58,
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: AnimatedDefaultTextStyle(
                      duration: motion.fast,
                      curve: AppMotion.standard,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 42,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -1,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: hasInput
                            ? (_type == TransactionType.income
                                  ? colors.success
                                  : colors.textPrimary)
                            : colors.textTertiary,
                      ),
                      child: Text(
                        amountDisplay,
                        key: const Key('quick_add_amount'),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ),
              ),

              if (_errorText != null) ...[
                const SizedBox(height: 4),
                Text(
                  _errorText!,
                  key: const Key('quick_add_error'),
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: colors.danger,
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
              const SizedBox(height: 12),

              // Account chip + top-8 category chips
              if (selectedAccount != null)
                Align(
                  alignment: Alignment.centerLeft,
                  child: _AccountChip(
                    account: selectedAccount,
                    canSwitch: accounts.length > 1,
                    onTap: () => _pickAccount(accounts, selectedAccount, money),
                  ),
                ),
              const SizedBox(height: 10),
              SizedBox(
                height: 40,
                child: categories.isEmpty
                    ? Center(
                        child: Text(
                          'Loading categories…',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 12,
                            color: colors.textSecondary,
                          ),
                        ),
                      )
                    : ListView.separated(
                        scrollDirection: Axis.horizontal,
                        itemCount: categories.length,
                        separatorBuilder: (_, _) => const SizedBox(width: 8),
                        itemBuilder: (context, index) {
                          final category = categories[index];
                          final selected = category.id == selectedCategory?.id;
                          return _CategoryChip(
                            category: category,
                            selected: selected,
                            onTap: () {
                              if (_saving || _saved) return;
                              ref.read(hapticsProvider).selection();
                              setState(() {
                                _selectedCategoryId = category.id;
                                _errorText = null;
                              });
                            },
                          );
                        },
                      ),
              ),
              const SizedBox(height: 14),

              // Custom 3x4 numeric keypad
              _NumericKeypad(
                showDecimal: currency.decimalDigits > 0,
                onDigit: (d) => _onDigit(d, currency.decimalDigits),
                onDot: () => _onDot(currency.decimalDigits),
                onBackspace: _onBackspace,
                onClearAll: _onClearAll,
              ),
              const SizedBox(height: 14),

              // Save button with animated checkmark morph
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  key: const Key('quick_add_save'),
                  onPressed: _saving || _saved
                      ? null
                      : () =>
                            _save(currency, selectedCategory, selectedAccount),
                  style: FilledButton.styleFrom(
                    backgroundColor: _saved
                        ? colors.success
                        : colors.brandStrong,
                    disabledBackgroundColor: _saved
                        ? colors.success
                        : colors.brandStrong.withValues(alpha: 0.6),
                    foregroundColor: colors.onBrand,
                    disabledForegroundColor: colors.onBrand,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: AnimatedSwitcher(
                    duration: motion.short,
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: animation,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: _saved
                        ? Row(
                            key: const ValueKey('saved'),
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.check_rounded,
                                size: 24,
                                color: colors.onBrand,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Saved',
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: colors.onBrand,
                                ),
                              ),
                            ],
                          )
                        : _saving
                        ? SizedBox(
                            key: const ValueKey('saving'),
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: colors.onBrand,
                            ),
                          )
                        : Text(
                            'Save ${_type.label}',
                            key: ValueKey('save_${_type.name}'),
                            style: AppFonts.ibmPlexSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: colors.onBrand,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TypeTogglePill extends StatelessWidget {
  const _TypeTogglePill({required this.selected, required this.onChanged});

  final TransactionType selected;
  final ValueChanged<TransactionType> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final type in const [
            TransactionType.expense,
            TransactionType.income,
          ])
            GestureDetector(
              key: Key('quick_add_type_${type.name}'),
              onTap: () => onChanged(type),
              child: AnimatedContainer(
                duration: motion.fast,
                curve: AppMotion.standard,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: selected == type
                      ? colors.brandStrong
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Text(
                  type.label,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected == type
                        ? colors.onBrand
                        : colors.textSecondary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AccountChip extends StatelessWidget {
  const _AccountChip({
    required this.account,
    required this.canSwitch,
    required this.onTap,
  });

  final Account account;
  final bool canSwitch;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Material(
      color: colors.surfaceMuted,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.outlineMuted),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const Key('quick_add_account_chip'),
        onTap: canSwitch ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.account_balance_wallet_outlined,
                size: 14,
                color: colors.brand,
              ),
              const SizedBox(width: 6),
              Text(
                account.name,
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              if (canSwitch) ...[
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: colors.textSecondary,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({
    required this.category,
    required this.selected,
    required this.onTap,
  });

  final Category category;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('quick_add_cat_${category.id}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: AnimatedContainer(
          duration: motion.fast,
          curve: AppMotion.standard,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? colors.brandContainer.withValues(alpha: 0.7)
                : colors.surfaceMuted,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? colors.brand : colors.outlineMuted,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                CategoryIcons.of(category.iconKey),
                size: 16,
                color: selected ? colors.brand : category.color,
              ),
              const SizedBox(width: 6),
              Text(
                category.label,
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.brand : colors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NumericKeypad extends StatelessWidget {
  const _NumericKeypad({
    required this.showDecimal,
    required this.onDigit,
    required this.onDot,
    required this.onBackspace,
    required this.onClearAll,
  });

  final bool showDecimal;
  final ValueChanged<String> onDigit;
  final VoidCallback onDot;
  final VoidCallback onBackspace;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _row(const ['1', '2', '3']),
        const SizedBox(height: 8),
        _row(const ['4', '5', '6']),
        const SizedBox(height: 8),
        _row(const ['7', '8', '9']),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: showDecimal
                  ? _KeypadButton(
                      key: const Key('qa_key_dot'),
                      label: '.',
                      semanticsLabel: 'Decimal point',
                      onTap: onDot,
                    )
                  : const SizedBox(height: 50),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KeypadButton(
                key: const Key('qa_key_0'),
                label: '0',
                onTap: () => onDigit('0'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _KeypadButton(
                key: const Key('qa_key_back'),
                icon: Icons.backspace_outlined,
                semanticsLabel: 'Delete digit',
                onTap: onBackspace,
                onLongPress: onClearAll,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _row(List<String> digits) {
    return Row(
      children: [
        for (var i = 0; i < digits.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _KeypadButton(
              key: Key('qa_key_${digits[i]}'),
              label: digits[i],
              onTap: () => onDigit(digits[i]),
            ),
          ),
        ],
      ],
    );
  }
}

class _KeypadButton extends StatelessWidget {
  const _KeypadButton({
    required this.onTap,
    this.label,
    this.icon,
    this.semanticsLabel,
    this.onLongPress,
    super.key,
  });

  final String? label;
  final IconData? icon;
  final String? semanticsLabel;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Semantics(
      button: true,
      label: semanticsLabel ?? label,
      child: Material(
        color: colors.surfaceMuted,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          child: SizedBox(
            height: 50,
            child: Center(
              child: icon != null
                  ? Icon(icon, size: 22, color: colors.textPrimary)
                  : Text(
                      label ?? '',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
