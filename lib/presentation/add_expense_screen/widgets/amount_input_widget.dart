import 'package:expensetracker/core/money/money_parser.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The large amount field with quick-amount chips.
class AmountInputWidget extends ConsumerWidget {
  /// Creates the amount card writing into [controller].
  const AmountInputWidget({super.key, required this.controller});

  /// Holds the amount as typed, in major units.
  final TextEditingController controller;

  /// Quick amounts offered below the field, in major units.
  static const List<int> _quickAmounts = [5, 10, 20, 50, 100];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colors = context.colors;
    final money = ref.watch(moneyFormatterProvider);
    final decimals = money.currency.decimalDigits;
    final pattern = decimals == 0
        ? RegExp(r'^\d+')
        : RegExp('^\\d+\\.?\\d{0,$decimals}');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Amount',
            style: AppFonts.ibmPlexSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: colors.textSecondary,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                money.currency.symbol,
                style: AppFonts.ibmPlexSans(
                  fontSize: 36,
                  fontWeight: FontWeight.w300,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(width: 4),
              Expanded(
                child: TextFormField(
                  key: const Key('amount_field'),
                  controller: controller,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: decimals > 0,
                  ),
                  inputFormatters: [FilteringTextInputFormatter.allow(pattern)],
                  style: AppFonts.ibmPlexSans(
                    fontSize: 44,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    letterSpacing: -1,
                  ),
                  decoration: InputDecoration(
                    hintText: money.formatPlain(0),
                    hintStyle: AppFonts.ibmPlexSans(
                      fontSize: 44,
                      fontWeight: FontWeight.w300,
                      color: colors.textTertiary,
                    ),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    contentPadding: EdgeInsets.zero,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter an amount';
                    final minor = MoneyParser.tryParse(
                      v,
                      decimalDigits: decimals,
                    );
                    if (minor == null || minor <= 0) {
                      return 'Enter a valid amount';
                    }
                    return null;
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Quick amount chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _quickAmounts.map((major) {
                final minor = major * money.currency.minorPerMajor;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () {
                      ref.read(hapticsProvider).selection();
                      controller.text = money.formatPlain(minor);
                    },
                    borderRadius: BorderRadius.circular(100),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: colors.brandContainer.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(100),
                        border: Border.all(
                          color: colors.brand.withValues(alpha: 0.25),
                        ),
                      ),
                      child: Text(
                        money.formatWhole(minor),
                        style: AppFonts.ibmPlexSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.brand,
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}
