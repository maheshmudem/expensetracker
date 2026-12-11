import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/platform/file_gateway.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/features/backup/application/backup_providers.dart';
import 'package:expensetracker/presentation/backup_screen/passphrase_dialog.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shown when the encrypted database cannot be opened (key lost, damaged
/// file, data from a newer app version).
///
/// Nothing is ever deleted automatically. The user chooses between trying
/// again, restoring a backup, or erasing the data to start over.
class StartupErrorScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const StartupErrorScreen({super.key});

  @override
  ConsumerState<StartupErrorScreen> createState() => _StartupErrorScreenState();
}

class _StartupErrorScreenState extends ConsumerState<StartupErrorScreen> {
  bool _busy = false;
  String? _message;

  Future<void> _restore() async {
    final file = await ref.read(fileGatewayProvider).pickFile();
    if (file == null || !mounted) return;
    final passphrase = await showPassphraseDialog(
      context,
      title: 'Restore backup',
      description: 'Enter the passphrase you chose when creating this backup.',
      confirmLabel: 'Restore',
    );
    if (passphrase == null || !mounted) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await ref
        .read(backupControllerProvider)
        .restore(file, passphrase);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result.failureOrNull?.message;
    });
  }

  Future<void> _erase() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Erase all data?',
            style: AppFonts.ibmPlexSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            'This permanently deletes every transaction, budget and your '
            'account from this device. It cannot be undone.',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              height: 1.5,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                'Erase',
                style: AppFonts.ibmPlexSans(
                  fontWeight: FontWeight.w700,
                  color: colors.danger,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    ref.read(hapticsProvider).warning();
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await ref.read(backupControllerProvider).eraseEverything();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = result.failureOrNull?.message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final error = ref.watch(databaseProvider).error;
    final description = error is Failure
        ? error.message
        : 'Your data could not be opened.';
    final canRetry =
        error is! StorageFailure ||
        error.reason != StorageFailureReason.keyMissing;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 80,
                  height: 80,
                  decoration: BoxDecoration(
                    color: colors.dangerContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.lock_reset_rounded,
                    color: colors.danger,
                    size: 38,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  "We can't open your data",
                  textAlign: TextAlign.center,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  description,
                  textAlign: TextAlign.center,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 14,
                    height: 1.5,
                    color: colors.textSecondary,
                  ),
                ),
                if (_message != null) ...[
                  const SizedBox(height: 16),
                  Text(
                    _message!,
                    textAlign: TextAlign.center,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colors.danger,
                    ),
                  ),
                ],
                const SizedBox(height: 28),
                if (_busy)
                  CircularProgressIndicator(color: colors.brand)
                else ...[
                  if (canRetry)
                    _button(
                      colors,
                      label: 'Try again',
                      icon: Icons.refresh_rounded,
                      onPressed: () => ref.invalidate(databaseProvider),
                      filled: true,
                    ),
                  _button(
                    colors,
                    label: 'Restore from backup',
                    icon: Icons.restore_rounded,
                    onPressed: _restore,
                    filled: !canRetry,
                  ),
                  _button(
                    colors,
                    label: 'Erase data and start over',
                    icon: Icons.delete_forever_rounded,
                    onPressed: _erase,
                    destructive: true,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _button(
    AppColors colors, {
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
    bool filled = false,
    bool destructive = false,
  }) {
    final fillColor = destructive ? colors.danger : colors.brandStrong;
    final outlineColor = destructive ? colors.danger : colors.brand;
    final text = Text(
      label,
      style: AppFonts.ibmPlexSans(fontSize: 14, fontWeight: FontWeight.w600),
    );
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SizedBox(
        width: double.infinity,
        height: 50,
        child: filled
            ? ElevatedButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: 20),
                label: text,
                style: ElevatedButton.styleFrom(
                  backgroundColor: fillColor,
                  foregroundColor: colors.onBrand,
                  elevation: 0,
                  shape: shape,
                ),
              )
            : OutlinedButton.icon(
                onPressed: onPressed,
                icon: Icon(icon, size: 20),
                label: text,
                style: OutlinedButton.styleFrom(
                  foregroundColor: outlineColor,
                  side: BorderSide(color: outlineColor.withValues(alpha: 0.5)),
                  shape: shape,
                ),
              ),
      ),
    );
  }
}
