import 'package:clock/clock.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/backup/application/backup_status_providers.dart';
import 'package:expensetracker/features/backup/domain/backup_status.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/widget/banner_card.dart';
import 'package:expensetracker/widget/security_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Stacks active Home banners: device security notice, backup reminder and
/// newly triggered budget threshold alerts.
///
/// Renders [SizedBox.shrink] when no banners are active.
class HomeBannersWidget extends ConsumerWidget {
  /// Creates the banner stack.
  const HomeBannersWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final securityVisible =
        ref.watch(deviceCompromisedProvider).value == true &&
        !ref.watch(securityBannerDismissedProvider);
    final backupDue = ref.watch(backupReminderDueProvider);
    final backupStatus = ref.watch(backupStatusProvider).value;
    final budgetAlerts = ref.watch(budgetAlertControllerProvider);

    if (!securityVisible && !backupDue && budgetAlerts.isEmpty) {
      return const SizedBox.shrink();
    }

    final haptics = ref.read(hapticsProvider);
    final banners = <Widget>[];

    if (securityVisible) {
      banners.add(const SecurityBanner());
    }

    if (backupDue) {
      final lastBackupAt = backupStatus?.lastBackupAt;
      final String message;
      if (lastBackupAt == null || backupStatus == null) {
        message = 'You have not made a backup yet.';
      } else {
        final days = BackupReminderRule.daysSince(
          lastBackupAt: lastBackupAt,
          installedAt: backupStatus.installedAt,
          now: clock.now(),
        );
        message = 'Last backup was $days ${days == 1 ? 'day' : 'days'} ago.';
      }
      banners.add(
        BannerCard(
          key: const Key('home_backup_banner'),
          icon: Icons.cloud_upload_outlined,
          title: 'Time to back up',
          message: message,
          tone: BannerTone.warning,
          actionLabel: 'Back up now',
          onAction: () {
            haptics.selection();
            context.push(AppRoutes.backupScreen);
          },
        ),
      );
    }

    for (final alert in budgetAlerts) {
      final isOver = alert.state == BudgetState.over;
      banners.add(
        BannerCard(
          key: Key('home_budget_alert_${alert.category.id}'),
          icon: isOver
              ? Icons.error_outline_rounded
              : Icons.warning_amber_rounded,
          title: isOver ? 'Over budget' : 'Budget warning',
          message: alert.message,
          tone: isOver ? BannerTone.danger : BannerTone.warning,
          onDismiss: () {
            haptics.selection();
            ref
                .read(budgetAlertControllerProvider.notifier)
                .dismiss(alert.category.id);
          },
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < banners.length; i++) ...[
            banners[i],
            if (i < banners.length - 1) const SizedBox(height: 10),
          ],
        ],
      ),
    );
  }
}
