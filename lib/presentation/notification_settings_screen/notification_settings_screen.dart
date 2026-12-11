import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/platform/notification_gateway.dart';
import 'package:expensetracker/features/reminders/application/reminder_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Local reminder, budget-alert and backup-reminder settings.
class NotificationSettingsScreen extends ConsumerStatefulWidget {
  /// Creates the notifications settings screen.
  const NotificationSettingsScreen({super.key});

  /// Human-readable label for a backup reminder interval in days (`0` = off).
  static String backupReminderLabel(int days) =>
      days == 0 ? 'Off' : 'Every $days days';

  @override
  ConsumerState<NotificationSettingsScreen> createState() =>
      _NotificationSettingsScreenState();
}

class _NotificationSettingsScreenState
    extends ConsumerState<NotificationSettingsScreen> {
  bool _togglingMaster = false;

  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _setMasterEnabled(bool enabled) async {
    if (_togglingMaster) return;
    setState(() => _togglingMaster = true);
    try {
      ref.read(hapticsProvider).selection();
      if (enabled) {
        final granted = await ref
            .read(notificationGatewayProvider)
            .requestPermission();
        if (!mounted) return;
        if (!granted) {
          _showSnack(
            'Enable notifications in your device settings to receive reminders.',
          );
          return;
        }
      }

      final result = await ref
          .read(settingsRepositoryProvider)
          .setNotificationsEnabled(enabled: enabled);
      if (!mounted) return;
      if (result.failureOrNull case final failure?) {
        _showSnack(failure.message);
        return;
      }

      await ref.read(reminderSchedulerProvider).reschedule();
    } finally {
      if (mounted) setState(() => _togglingMaster = false);
    }
  }

  Future<void> _setBudgetAlertsEnabled(bool enabled) async {
    ref.read(hapticsProvider).selection();
    final result = await ref
        .read(settingsRepositoryProvider)
        .setBudgetAlertsEnabled(enabled: enabled);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
    }
  }

  Future<void> _openBackupReminderPicker(int currentDays) async {
    final colors = context.colors;
    final chosen = await showModalBottomSheet<int>(
      context: context,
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
                  'Backup reminder',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'How often to remind you to save an encrypted backup.',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final days in AppSettings.backupReminderChoices)
                  ListTile(
                    key: Key('backup_reminder_option_$days'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    title: Text(
                      NotificationSettingsScreen.backupReminderLabel(days),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: days == currentDays
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: colors.textPrimary,
                      ),
                    ),
                    trailing: days == currentDays
                        ? Icon(Icons.check_rounded, color: colors.brand)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(days),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    if (chosen == null || !mounted) return;
    ref.read(hapticsProvider).selection();
    final result = await ref
        .read(settingsRepositoryProvider)
        .setBackupReminderDays(chosen);
    if (!mounted) return;
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
      return;
    }
    await ref.read(reminderSchedulerProvider).reschedule();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Notifications')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _sectionLabel(colors, 'General'),
          const SizedBox(height: 8),
          _card(
            colors,
            children: [
              _settingRow(
                colors,
                icon: Icons.notifications_active_outlined,
                title: 'Reminders & Alerts',
                subtitle: settings.notificationsEnabled
                    ? 'On-device reminders are enabled'
                    : 'All local notifications are turned off',
                trailing: Switch(
                  key: const Key('notifications_master_switch'),
                  value: settings.notificationsEnabled,
                  onChanged: _togglingMaster ? null : _setMasterEnabled,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _sectionLabel(colors, 'Categories'),
          const SizedBox(height: 8),
          _card(
            colors,
            children: [
              _settingRow(
                colors,
                icon: Icons.pie_chart_outline_rounded,
                title: 'Budget alerts',
                subtitle:
                    'Notify when a category reaches 80% or goes over budget',
                trailing: Switch(
                  key: const Key('notifications_budget_alerts_switch'),
                  value: settings.budgetAlertsEnabled,
                  onChanged: _setBudgetAlertsEnabled,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              _divider(colors),
              _settingRow(
                colors,
                key: const Key('notifications_bill_reminders_tile'),
                icon: Icons.repeat_rounded,
                title: 'Recurring bill reminders',
                subtitle: 'Configure reminders per bill',
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.textTertiary,
                ),
                onTap: () => context.push(AppRoutes.recurringScreen),
              ),
              _divider(colors),
              _settingRow(
                colors,
                key: const Key('notifications_backup_reminder_tile'),
                icon: Icons.backup_outlined,
                title: 'Backup reminder',
                subtitle: NotificationSettingsScreen.backupReminderLabel(
                  settings.backupReminderDays,
                ),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.textTertiary,
                ),
                onTap: () =>
                    _openBackupReminderPicker(settings.backupReminderDays),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Container(
            key: const Key('notifications_privacy_callout'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.brandContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: colors.brand.withValues(alpha: 0.28)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, size: 20, color: colors.brand),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Private by design',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Notifications never show amounts and stay hidden on '
                        'your lock screen.',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 12,
                          height: 1.4,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(AppColors colors, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: AppFonts.ibmPlexSans(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  Widget _card(AppColors colors, {required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.outlineMuted),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _iconBox(AppColors colors, IconData icon) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: colors.brandContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, size: 18, color: colors.brand),
    );
  }

  Widget _divider(AppColors colors) {
    return Divider(height: 1, indent: 66, color: colors.outlineMuted);
  }

  Widget _settingRow(
    AppColors colors, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Widget trailing,
    VoidCallback? onTap,
    Key? key,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            _iconBox(colors, icon),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            trailing,
          ],
        ),
      ),
    );
  }
}
