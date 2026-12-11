import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/presentation/security_settings_screen/widgets/pin_setup_sheet.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/security_banner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// App lock, PIN, biometric unlock, auto-lock timing and privacy settings.
class SecuritySettingsScreen extends ConsumerStatefulWidget {
  /// Creates the security settings screen.
  const SecuritySettingsScreen({super.key});

  @override
  ConsumerState<SecuritySettingsScreen> createState() =>
      _SecuritySettingsScreenState();
}

class _SecuritySettingsScreenState
    extends ConsumerState<SecuritySettingsScreen> {
  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _setAppLock(bool enabled) async {
    ref.read(hapticsProvider).selection();
    final result = await ref
        .read(settingsRepositoryProvider)
        .setAppLockEnabled(enabled: enabled);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
    }
  }

  Future<void> _setBiometric(bool enabled) async {
    ref.read(hapticsProvider).selection();
    final result = await setBiometricLock(ref, enabled: enabled);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
    }
  }

  Future<void> _setHideAmounts(bool hide) async {
    ref.read(hapticsProvider).selection();
    final result = await ref
        .read(settingsRepositoryProvider)
        .setHideAmounts(hide: hide);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
    }
  }

  Future<void> _openPinSetup({required bool isChanging}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PinSetupSheet(isChanging: isChanging),
    );
    if (saved == true) {
      _showSnack(isChanging ? 'PIN updated.' : 'PIN saved.');
    }
  }

  Future<void> _confirmRemovePin() async {
    final colors = context.colors;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'Remove PIN?',
          style: AppFonts.ibmPlexSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: colors.textPrimary,
          ),
        ),
        content: Text(
          'You can still unlock ExpenseTracker with your account password.',
          style: AppFonts.ibmPlexSans(
            fontSize: 14,
            color: colors.textSecondary,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: colors.danger),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final result = await ref.read(authRepositoryProvider).removePin();
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
      return;
    }
    ref.read(hapticsProvider).light();
    _showSnack('PIN removed.');
  }

  Future<void> _openAutoLockPicker(int currentSeconds) async {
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
                  'Lock after',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'How long after leaving the app before it locks.',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                for (final seconds in AppSettings.autoLockChoices)
                  ListTile(
                    key: Key('auto_lock_option_$seconds'),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    title: Text(
                      autoLockLabel(seconds),
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: seconds == currentSeconds
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: colors.textPrimary,
                      ),
                    ),
                    trailing: seconds == currentSeconds
                        ? Icon(Icons.check_rounded, color: colors.brand)
                        : null,
                    onTap: () => Navigator.of(sheetContext).pop(seconds),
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
        .setAutoLockSeconds(chosen);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
    }
  }

  /// Human-readable label for an auto-lock delay in seconds.
  static String autoLockLabel(int seconds) {
    return switch (seconds) {
      0 => 'Immediately',
      30 => '30 seconds',
      60 => '1 minute',
      300 => '5 minutes',
      900 => '15 minutes',
      < 60 => '$seconds seconds',
      _ => '${seconds ~/ 60} minutes',
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final hasPin = ref.watch(hasPinProvider).value ?? false;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Security')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          const SecurityBanner(padding: EdgeInsets.only(bottom: 16)),
          _sectionLabel(colors, 'App Lock'),
          const SizedBox(height: 8),
          _card(
            colors,
            children: [
              _settingRow(
                colors,
                icon: Icons.lock_outline_rounded,
                title: 'App lock',
                subtitle: 'Require unlock on launch and after leaving the app',
                trailing: Switch(
                  key: const Key('security_app_lock_switch'),
                  value: settings.appLockEnabled,
                  onChanged: _setAppLock,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              _divider(colors),
              _buildPinRow(colors, hasPin: hasPin),
              _divider(colors),
              _settingRow(
                colors,
                icon: Icons.fingerprint_rounded,
                title: 'Biometric unlock',
                subtitle: 'Use fingerprint or face unlock',
                trailing: Switch(
                  key: const Key('security_biometric_switch'),
                  value: settings.biometricEnabled,
                  onChanged: _setBiometric,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              _divider(colors),
              _settingRow(
                colors,
                key: const Key('security_auto_lock_tile'),
                icon: Icons.timer_outlined,
                title: 'Lock after',
                subtitle: autoLockLabel(settings.autoLockSeconds),
                trailing: Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: colors.textTertiary,
                ),
                onTap: () => _openAutoLockPicker(settings.autoLockSeconds),
              ),
            ],
          ),
          const SizedBox(height: 20),
          _sectionLabel(colors, 'Privacy'),
          const SizedBox(height: 8),
          _card(
            colors,
            children: [
              _settingRow(
                colors,
                icon: Icons.visibility_off_outlined,
                title: 'Hide amounts',
                subtitle:
                    'Mask balances and totals when using the app in public',
                trailing: Switch(
                  key: const Key('security_hide_amounts_switch'),
                  value: settings.hideAmounts,
                  onChanged: _setHideAmounts,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPinRow(AppColors colors, {required bool hasPin}) {
    if (!hasPin) {
      return _settingRow(
        colors,
        key: const Key('security_pin_row'),
        icon: Icons.dialpad_rounded,
        title: 'Unlock with PIN',
        subtitle: 'Set a 4–6 digit PIN for quick unlock',
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Set PIN',
              style: AppFonts.ibmPlexSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: colors.brand,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: colors.textTertiary,
            ),
          ],
        ),
        onTap: () => _openPinSetup(isChanging: false),
      );
    }

    return Padding(
      key: const Key('security_pin_row'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconBox(colors, Icons.dialpad_rounded),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Unlock with PIN',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'PIN is set for quick unlock',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    color: colors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  children: [
                    TextButton(
                      key: const Key('security_change_pin_button'),
                      onPressed: () => _openPinSetup(isChanging: true),
                      style: TextButton.styleFrom(
                        foregroundColor: colors.brand,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Change PIN',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    TextButton(
                      key: const Key('security_remove_pin_button'),
                      onPressed: _confirmRemovePin,
                      style: TextButton.styleFrom(
                        foregroundColor: colors.danger,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(0, 32),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(
                        'Remove PIN',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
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
