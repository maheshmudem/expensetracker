import 'dart:async';

import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/recurring/application/recurring_providers.dart';
import 'package:expensetracker/features/recurring/domain/recurring.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/presentation/recurring_screen/widgets/recurring_sheet.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:expensetracker/widget/empty_state_widget.dart';
import 'package:expensetracker/widget/loading_skeleton_widget.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

enum _RecurringAction { togglePause, edit, delete }

/// Manage recurring transactions and subscriptions.
class RecurringScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const RecurringScreen({super.key});

  @override
  ConsumerState<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends ConsumerState<RecurringScreen> {
  void _openSheet([RecurringRule? rule]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RecurringSheet(rule: rule),
    );
  }

  void _report(Result<void> result, {String? success}) {
    if (!mounted) return;
    final message = result.failureOrNull?.message ?? success;
    if (message != null) showSnack(ScaffoldMessenger.of(context), message);
  }

  Future<void> _onAction(RecurringRule rule, _RecurringAction action) async {
    final repo = ref.read(recurringRepositoryProvider);
    final scheduler = ref.read(reminderSchedulerProvider);
    switch (action) {
      case _RecurringAction.togglePause:
        final nextPaused = !rule.isPaused;
        final res = await repo.setPaused(rule.id, paused: nextPaused);
        if (res.isOk) {
          unawaited(scheduler.reschedule());
          if (mounted) ref.read(hapticsProvider).selection();
        }
        _report(res, success: nextPaused ? 'Rule paused' : 'Rule resumed');
      case _RecurringAction.edit:
        _openSheet(rule);
      case _RecurringAction.delete:
        final confirmed = await _confirmDelete(rule);
        if (confirmed != true || !mounted) return;
        final res = await repo.delete(rule.id);
        if (res.isOk) {
          unawaited(scheduler.reschedule());
          if (mounted) ref.read(hapticsProvider).warning();
        }
        _report(res, success: 'Recurring rule deleted');
    }
  }

  Future<bool?> _confirmDelete(RecurringRule rule) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Delete recurring rule?',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            '"${rule.title}" will stop repeating. Transactions it already '
            'created will be kept.',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              height: 1.5,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancel',
                style: AppFonts.ibmPlexSans(color: colors.brand),
              ),
            ),
            TextButton(
              key: const Key('confirm_delete_recurring'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                'Delete',
                style: AppFonts.ibmPlexSans(
                  color: colors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  static String _cadenceText(RecurringRule rule) {
    final step = rule.interval;
    final cadence = switch (rule.frequency) {
      Frequency.daily => step == 1 ? 'Every day' : 'Every $step days',
      Frequency.weekly => step == 1 ? 'Every week' : 'Every $step weeks',
      Frequency.monthly => step == 1 ? 'Every month' : 'Every $step months',
      Frequency.yearly => step == 1 ? 'Every year' : 'Every $step years',
    };
    if (rule.isEnded) return '$cadence · ended';
    if (rule.isPaused) return cadence;
    final nextLabel = DateFormat(
      'MMM d',
    ).format(LocalDate.parse(rule.nextDate));
    return '$cadence · next $nextLabel';
  }

  static String _reminderBadge(int days) => switch (days) {
    0 => 'Same day',
    1 => '1d before',
    _ => '${days}d before',
  };

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rulesAsync = ref.watch(recurringRulesProvider);
    final summaryAsync = ref.watch(subscriptionsSummaryProvider);
    final money = ref.watch(moneyFormatterProvider);

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Recurring & Subscriptions')),
      floatingActionButton: FloatingActionButton(
        key: const Key('recurring_add_fab'),
        onPressed: _openSheet,
        backgroundColor: colors.brandStrong,
        foregroundColor: colors.onBrand,
        tooltip: 'Add recurring rule',
        child: const Icon(Icons.add_rounded),
      ),
      body: rulesAsync.when(
        loading: () => _buildLoading(),
        error: (_, _) => Center(
          child: Text(
            'Recurring rules could not be loaded.',
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
        ),
        data: (rules) {
          final summary =
              summaryAsync.value ??
              const SubscriptionSummary(monthlyTotalMinor: 0, count: 0);
          return _buildBody(colors, money, summary, rules);
        },
      ),
    );
  }

  Widget _buildLoading() {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: const [
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 128,
          borderRadius: 20,
        ),
        SizedBox(height: 20),
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 76,
          borderRadius: 16,
        ),
        SizedBox(height: 12),
        LoadingSkeletonWidget(
          width: double.infinity,
          height: 76,
          borderRadius: 16,
        ),
      ],
    );
  }

  Widget _buildBody(
    AppColors colors,
    MoneyFormatter money,
    SubscriptionSummary summary,
    List<RecurringRule> rules,
  ) {
    final expenses = rules
        .where((r) => r.type == TransactionType.expense)
        .toList();
    final incomes = rules
        .where((r) => r.type == TransactionType.income)
        .toList();
    final transfers = rules
        .where((r) => r.type == TransactionType.transfer)
        .toList();

    var stagger = 0;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      children: [
        StaggeredItem(
          index: stagger++,
          child: _buildHeroCard(colors, money, summary),
        ),
        const SizedBox(height: 20),
        if (rules.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 32),
            child: EmptyStateWidget(
              icon: Icons.repeat_rounded,
              title: 'No recurring rules yet',
              description:
                  'Automate bills, subscriptions, salary, or regular transfers.',
              ctaLabel: 'Add recurring',
              onCta: _openSheet,
            ),
          ),
        if (expenses.isNotEmpty) ...[
          StaggeredItem(
            index: stagger++,
            child: _buildSection(
              colors,
              money,
              'Bills & Subscriptions',
              expenses,
            ),
          ),
          const SizedBox(height: 20),
        ],
        if (incomes.isNotEmpty) ...[
          StaggeredItem(
            index: stagger++,
            child: _buildSection(colors, money, 'Income', incomes),
          ),
          const SizedBox(height: 20),
        ],
        if (transfers.isNotEmpty)
          StaggeredItem(
            index: stagger++,
            child: _buildSection(colors, money, 'Transfers', transfers),
          ),
      ],
    );
  }

  Widget _buildHeroCard(
    AppColors colors,
    MoneyFormatter money,
    SubscriptionSummary summary,
  ) {
    final badgeLabel = summary.count == 1
        ? '1 active bill'
        : '${summary.count} active bills';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: colors.heroGradient,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Monthly recurring',
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: colors.onBrand.withValues(alpha: 0.85),
                ),
              ),
              Container(
                key: const Key('recurring_active_count'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.onBrand.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  badgeLabel,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.onBrand,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: AnimatedMoney(
              minor: summary.monthlyTotalMinor,
              formatter: money,
              textKey: const Key('recurring_monthly_total'),
              style: AppFonts.ibmPlexSans(
                fontSize: 30,
                fontWeight: FontWeight.w700,
                letterSpacing: -0.5,
                color: colors.onBrand,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Estimated monthly total across active bills & subscriptions',
            style: AppFonts.ibmPlexSans(
              fontSize: 11,
              color: colors.onBrand.withValues(alpha: 0.72),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection(
    AppColors colors,
    MoneyFormatter money,
    String title,
    List<RecurringRule> rules,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: AppFonts.ibmPlexSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.8,
              color: colors.textSecondary,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: colors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.outlineMuted),
            boxShadow: [
              BoxShadow(
                color: colors.shadow.withValues(alpha: 0.08),
                blurRadius: 14,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              for (final (index, rule) in rules.indexed) ...[
                _buildRow(
                  colors,
                  money,
                  rule,
                  isFirst: index == 0,
                  isLast: index == rules.length - 1,
                ),
                if (index != rules.length - 1)
                  Divider(
                    height: 1,
                    thickness: 1,
                    indent: 66,
                    color: colors.outlineMuted,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRow(
    AppColors colors,
    MoneyFormatter money,
    RecurringRule rule, {
    required bool isFirst,
    required bool isLast,
  }) {
    final isTransfer = rule.type == TransactionType.transfer;
    final accent = isTransfer ? colors.info : rule.color;
    final iconData = isTransfer
        ? Icons.swap_horiz_rounded
        : CategoryIcons.of(rule.iconKey);
    final amountColor = switch (rule.type) {
      TransactionType.income => colors.success,
      TransactionType.transfer => colors.info,
      TransactionType.expense => colors.textPrimary,
    };

    final Widget content = Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(iconData, size: 20, color: accent),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      rule.title,
                      key: Key('recurring_title_${rule.id}'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  if (rule.isPaused) ...[
                    const SizedBox(width: 6),
                    Container(
                      key: Key('recurring_paused_${rule.id}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.warningContainer,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Paused',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: colors.warning,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                _cadenceText(rule),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
              if (rule.remindDaysBefore != null) ...[
                const SizedBox(height: 4),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.notifications_active_outlined,
                      size: 12,
                      color: colors.brand,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      _reminderBadge(rule.remindDaysBefore!),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: colors.brand,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          money.format(rule.amountMinor),
          key: Key('recurring_amount_${rule.id}'),
          style: AppFonts.ibmPlexSans(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: amountColor,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );

    return InkWell(
      key: Key('recurring_row_${rule.id}'),
      onTap: () => _openSheet(rule),
      borderRadius: BorderRadius.vertical(
        top: isFirst ? const Radius.circular(20) : Radius.zero,
        bottom: isLast ? const Radius.circular(20) : Radius.zero,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        child: Row(
          children: [
            Expanded(
              child: rule.isPaused
                  ? Opacity(opacity: 0.65, child: content)
                  : content,
            ),
            PopupMenuButton<_RecurringAction>(
              key: Key('recurring_menu_${rule.id}'),
              tooltip: 'Recurring options',
              icon: Icon(
                Icons.more_vert_rounded,
                size: 20,
                color: colors.textSecondary,
              ),
              onSelected: (action) => _onAction(rule, action),
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: _RecurringAction.togglePause,
                  child: Text(rule.isPaused ? 'Resume' : 'Pause'),
                ),
                const PopupMenuItem(
                  value: _RecurringAction.edit,
                  child: Text('Edit'),
                ),
                const PopupMenuItem(
                  value: _RecurringAction.delete,
                  child: Text('Delete'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
