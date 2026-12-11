import 'dart:io';

import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/error/result.dart';
import 'package:expensetracker/core/platform/file_gateway.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/backup/application/backup_providers.dart';
import 'package:expensetracker/presentation/backup_screen/passphrase_dialog.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _Job { backup, restore, csv, erase }

/// Encrypted backup, restore, CSV export and erasing all data.
class BackupScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const BackupScreen({super.key});

  @override
  ConsumerState<BackupScreen> createState() => _BackupScreenState();
}

class _BackupScreenState extends ConsumerState<BackupScreen> {
  /// The action currently running, if any. Only one runs at a time.
  _Job? _job;

  void _setJob(_Job? job) {
    if (mounted) setState(() => _job = job);
  }

  /// Shares [file] and always removes it from the export folder afterwards.
  /// Returns an error text when the share sheet could not be opened.
  Future<String?> _shareAndClean(
    FileGateway gateway,
    BackupController controller,
    File file,
    String subject,
  ) async {
    try {
      await gateway.shareFile(file, subject: subject);
      return null;
    } on Exception {
      return 'The file could not be shared.';
    } finally {
      await controller.cleanExports();
    }
  }

  Future<void> _createBackup() async {
    final passphrase = await showPassphraseDialog(
      context,
      title: 'Create encrypted backup',
      description:
          'Choose a passphrase for this backup. It cannot be recovered if '
          'you forget it, and without it the backup cannot be restored.',
      confirmLabel: 'Create',
      confirm: true,
    );
    if (passphrase == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(backupControllerProvider);
    final gateway = ref.read(fileGatewayProvider);
    _setJob(_Job.backup);
    final result = await controller.createBackup(passphrase);
    final file = result.valueOrNull;
    final problem = file == null
        ? result.failureOrNull?.message
        : await _shareAndClean(
            gateway,
            controller,
            file,
            'ExpenseTracker backup',
          );
    _setJob(null);
    if (problem != null) showSnack(messenger, problem);
  }

  Future<void> _restore() async {
    final confirmed = await _confirm(
      title: 'Restore from backup?',
      message:
          'All current data on this device is replaced by the contents of '
          'the backup. This cannot be undone.',
      action: 'Choose file',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    ref.read(hapticsProvider).warning();
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(backupControllerProvider);
    final File? file;
    try {
      file = await ref.read(fileGatewayProvider).pickFile();
    } on Exception {
      showSnack(messenger, 'The file could not be opened.');
      return;
    }
    if (file == null || !mounted) return;
    final passphrase = await showPassphraseDialog(
      context,
      title: 'Restore backup',
      description: 'Enter the passphrase you chose when creating this backup.',
      confirmLabel: 'Restore',
    );
    if (passphrase == null || !mounted) return;
    _setJob(_Job.restore);
    final result = await controller.restore(file, passphrase);
    // The data layer restarts after a restore and the router may already
    // have left this screen: `_setJob` only touches state while mounted.
    _setJob(null);
    showSnack(messenger, result.failureOrNull?.message ?? 'Backup restored');
  }

  Future<void> _exportCsv() async {
    final confirmed = await _confirm(
      title: 'Export without encryption?',
      message:
          'The CSV file is NOT encrypted. Anyone who gets the file can read '
          'all of your transactions.',
      action: 'Export',
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(backupControllerProvider);
    final gateway = ref.read(fileGatewayProvider);
    _setJob(_Job.csv);
    final result = await controller.exportCsv();
    final file = result.valueOrNull;
    final problem = file == null
        ? result.failureOrNull?.message
        : await _shareAndClean(
            gateway,
            controller,
            file,
            'ExpenseTracker transactions',
          );
    _setJob(null);
    if (problem != null) showSnack(messenger, problem);
  }

  Future<void> _erase() async {
    final password = await showDialog<String>(
      context: context,
      builder: (_) => const _PasswordDialog(),
    );
    if (password == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final controller = ref.read(backupControllerProvider);
    _setJob(_Job.erase);
    final Result<void> check = await ref
        .read(authRepositoryProvider)
        .verifyPassword(password);
    final Failure? refused = check.failureOrNull;
    if (refused != null) {
      _setJob(null);
      showSnack(messenger, refused.message);
      return;
    }
    if (!mounted) return;
    final confirmed = await _confirm(
      title: 'Erase all data?',
      message:
          'This permanently deletes every transaction, budget and your '
          'account from this device. It cannot be undone.',
      action: 'Erase everything',
      destructive: true,
    );
    if (!confirmed) {
      _setJob(null);
      return;
    }
    ref.read(hapticsProvider).warning();
    final result = await controller.eraseEverything();
    _setJob(null);
    final failure = result.failureOrNull;
    if (failure != null) showSnack(messenger, failure.message);
  }

  Future<bool> _confirm({
    required String title,
    required String message,
    required String action,
    bool destructive = false,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            title,
            style: AppFonts.ibmPlexSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            message,
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              height: 1.5,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                'Cancel',
                style: AppFonts.ibmPlexSans(color: colors.textSecondary),
              ),
            ),
            TextButton(
              key: const Key('backup_confirm_button'),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                action,
                style: AppFonts.ibmPlexSans(
                  fontWeight: FontWeight.w700,
                  color: destructive ? colors.danger : colors.brand,
                ),
              ),
            ),
          ],
        );
      },
    );
    return confirmed ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Backup & Export')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
        children: [
          StaggeredItem(
            index: 0,
            child: _buildCard(
              colors,
              job: _Job.backup,
              icon: Icons.lock_outline_rounded,
              title: 'Create encrypted backup',
              description:
                  'Saves all your data in one file, encrypted with a passphrase '
                  'you choose.',
              buttonLabel: 'Create backup',
              onPressed: _createBackup,
            ),
          ),
          const SizedBox(height: 16),
          StaggeredItem(
            index: 1,
            child: _buildCard(
              colors,
              job: _Job.restore,
              icon: Icons.restore_rounded,
              title: 'Restore from backup',
              description:
                  'Replaces all data on this device with the contents of a '
                  'backup file.',
              buttonLabel: 'Restore backup',
              onPressed: _restore,
            ),
          ),
          const SizedBox(height: 16),
          StaggeredItem(
            index: 2,
            child: _buildCard(
              colors,
              job: _Job.csv,
              icon: Icons.table_chart_outlined,
              title: 'Export transactions (CSV)',
              description:
                  'Creates a spreadsheet file of all transactions; this file is '
                  'not encrypted.',
              buttonLabel: 'Export CSV',
              onPressed: _exportCsv,
            ),
          ),
          const SizedBox(height: 24),
          StaggeredItem(
            index: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Text(
                    'Danger Zone',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: colors.danger,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _buildCard(
                  colors,
                  job: _Job.erase,
                  icon: Icons.delete_forever_rounded,
                  title: 'Erase all data',
                  description:
                      'Permanently deletes everything stored by this app on this '
                      'device, including your account.',
                  buttonLabel: 'Erase all data',
                  onPressed: _erase,
                  destructive: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(
    AppColors colors, {
    required _Job job,
    required IconData icon,
    required String title,
    required String description,
    required String buttonLabel,
    required VoidCallback onPressed,
    bool destructive = false,
  }) {
    final color = destructive ? colors.danger : colors.brand;
    final containerColor = destructive
        ? colors.dangerContainer
        : colors.brandContainer.withValues(alpha: 0.45);
    final working = _job == job;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: destructive
              ? colors.danger.withValues(alpha: 0.25)
              : colors.outlineMuted,
        ),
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
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: containerColor,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: AppFonts.ibmPlexSans(
              fontSize: 12,
              height: 1.5,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          if (working)
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                key: Key('backup_progress_${job.name}'),
                minHeight: 8,
                backgroundColor: colors.outlineMuted,
                valueColor: AlwaysStoppedAnimation<Color>(color),
              ),
            )
          else
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                key: Key('backup_action_${job.name}'),
                // One action at a time: the others wait.
                onPressed: _job == null ? onPressed : null,
                style: OutlinedButton.styleFrom(
                  foregroundColor: color,
                  side: BorderSide(color: color.withValues(alpha: 0.5)),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  buttonLabel,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Asks for the account password before erasing. Returns `null` on cancel.
class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog();

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _formKey = GlobalKey<FormState>();
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_ctrl.text);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        'Confirm your password',
        style: AppFonts.ibmPlexSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: colors.textPrimary,
        ),
      ),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Enter your account password to continue with erasing all '
              'data.',
              style: AppFonts.ibmPlexSans(
                fontSize: 13,
                height: 1.5,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('erase_password_field'),
              controller: _ctrl,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Password'),
              validator: (value) =>
                  (value?.isEmpty ?? true) ? 'Enter your password' : null,
              onFieldSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(
            'Cancel',
            style: AppFonts.ibmPlexSans(color: colors.textSecondary),
          ),
        ),
        TextButton(
          onPressed: _submit,
          child: Text(
            'Continue',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.danger,
            ),
          ),
        ),
      ],
    );
  }
}
