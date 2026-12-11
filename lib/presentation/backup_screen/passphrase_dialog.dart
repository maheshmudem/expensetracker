import 'package:expensetracker/features/backup/domain/backup_rules.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';

/// Asks for a backup passphrase. Returns `null` when cancelled.
///
/// With [confirm] the passphrase must be typed twice and meet the minimum
/// length (creating a backup); without it any non-empty text is accepted
/// (restoring).
Future<String?> showPassphraseDialog(
  BuildContext context, {
  required String title,
  required String description,
  required String confirmLabel,
  bool confirm = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (context) => _PassphraseDialog(
      title: title,
      description: description,
      confirmLabel: confirmLabel,
      confirm: confirm,
    ),
  );
}

class _PassphraseDialog extends StatefulWidget {
  const _PassphraseDialog({
    required this.title,
    required this.description,
    required this.confirmLabel,
    required this.confirm,
  });

  final String title;
  final String description;
  final String confirmLabel;
  final bool confirm;

  @override
  State<_PassphraseDialog> createState() => _PassphraseDialogState();
}

class _PassphraseDialogState extends State<_PassphraseDialog> {
  final _formKey = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _second = TextEditingController();
  bool _obscure = true;

  @override
  void dispose() {
    _first.dispose();
    _second.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(_first.text);
  }

  InputDecoration _decoration(String hint) => InputDecoration(
    hintText: hint,
    suffixIcon: IconButton(
      icon: Icon(
        _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
        size: 20,
      ),
      onPressed: () => setState(() => _obscure = !_obscure),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Text(
        widget.title,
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
              widget.description,
              style: AppFonts.ibmPlexSans(
                fontSize: 13,
                height: 1.5,
                color: colors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            TextFormField(
              key: const Key('passphrase_field'),
              controller: _first,
              obscureText: _obscure,
              autofocus: true,
              decoration: _decoration('Passphrase'),
              validator: (value) => widget.confirm
                  ? BackupRules.validatePassphrase(value)
                  : (value?.isEmpty ?? true)
                  ? 'Enter the passphrase'
                  : null,
              onFieldSubmitted: (_) {
                if (!widget.confirm) _submit();
              },
            ),
            if (widget.confirm) ...[
              const SizedBox(height: 12),
              TextFormField(
                key: const Key('passphrase_confirm_field'),
                controller: _second,
                obscureText: _obscure,
                decoration: _decoration('Repeat passphrase'),
                validator: (value) =>
                    value == _first.text ? null : 'Passphrases do not match',
                onFieldSubmitted: (_) => _submit(),
              ),
            ],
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
            widget.confirmLabel,
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.brand,
            ),
          ),
        ),
      ],
    );
  }
}
