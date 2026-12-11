import 'package:expensetracker/core/money/currency.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Bottom sheet that changes the user's name and email.
class EditProfileSheet extends ConsumerStatefulWidget {
  /// Creates the sheet.
  const EditProfileSheet({super.key});

  @override
  ConsumerState<EditProfileSheet> createState() => _EditProfileSheetState();
}

class _EditProfileSheetState extends ConsumerState<EditProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _emailCtrl;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final user = ref.read(userProvider).value;
    _nameCtrl = TextEditingController(text: user?.displayName ?? '');
    _emailCtrl = TextEditingController(text: user?.email ?? '');
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authRepositoryProvider)
        .updateProfile(name: _nameCtrl.text, email: _emailCtrl.text);
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure.message;
      });
      return;
    }
    ref.read(hapticsProvider).success();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnack(messenger, 'Profile updated');
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _formKey,
      child: SheetFrame(
        title: 'Edit Profile',
        children: [
          TextFormField(
            key: const Key('edit_profile_name'),
            controller: _nameCtrl,
            textCapitalization: TextCapitalization.words,
            validator: AuthRules.validateName,
            decoration: const InputDecoration(
              labelText: 'Full Name',
              prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('edit_profile_email'),
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            validator: AuthRules.validateEmail,
            decoration: const InputDecoration(
              labelText: 'Email Address',
              prefixIcon: Icon(Icons.email_outlined, size: 20),
            ),
          ),
          const SizedBox(height: 24),
          SheetError(_error),
          SheetPrimaryButton(
            label: 'Save Changes',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet that replaces the account password.
class ChangePasswordSheet extends ConsumerStatefulWidget {
  /// Creates the sheet.
  const ChangePasswordSheet({super.key});

  @override
  ConsumerState<ChangePasswordSheet> createState() =>
      _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _currentCtrl = TextEditingController();
  final _newCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _currentCtrl.dispose();
    _newCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authRepositoryProvider)
        .changePassword(
          currentPassword: _currentCtrl.text,
          newPassword: _newCtrl.text,
        );
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure.message;
      });
      return;
    }
    ref.read(hapticsProvider).success();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    showSnack(messenger, 'Password changed');
  }

  InputDecoration _decoration(String label) => InputDecoration(
    labelText: label,
    prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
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
    return Form(
      key: _formKey,
      child: SheetFrame(
        title: 'Change Password',
        children: [
          TextFormField(
            key: const Key('current_password_field'),
            controller: _currentCtrl,
            obscureText: _obscure,
            validator: (value) =>
                (value?.isEmpty ?? true) ? 'Enter your current password' : null,
            decoration: _decoration('Current Password'),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('new_password_field'),
            controller: _newCtrl,
            obscureText: _obscure,
            validator: AuthRules.validateNewPassword,
            decoration: _decoration('New Password'),
          ),
          const SizedBox(height: 14),
          TextFormField(
            key: const Key('confirm_password_field'),
            controller: _confirmCtrl,
            obscureText: _obscure,
            validator: (value) =>
                value == _newCtrl.text ? null : 'Passwords do not match',
            decoration: _decoration('Confirm New Password'),
          ),
          const SizedBox(height: 24),
          SheetError(_error),
          SheetPrimaryButton(
            label: 'Update Password',
            busy: _busy,
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}

/// Bottom sheet that selects the display currency.
class CurrencySheet extends ConsumerStatefulWidget {
  /// Creates the sheet.
  const CurrencySheet({super.key});

  @override
  ConsumerState<CurrencySheet> createState() => _CurrencySheetState();
}

class _CurrencySheetState extends ConsumerState<CurrencySheet> {
  bool _busy = false;
  String? _error;

  Future<void> _select(Currency currency) async {
    if (_busy) return;
    ref.read(hapticsProvider).selection();
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(settingsRepositoryProvider)
        .setCurrency(currency);
    if (!mounted) return;
    final failure = result.failureOrNull;
    if (failure != null) {
      setState(() {
        _busy = false;
        _error = failure.message;
      });
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final current =
        (ref.watch(settingsProvider).value ?? AppSettings.defaults).currency;
    return SheetFrame(
      title: 'Currency',
      children: [
        Text(
          'All amounts are shown in the currency you choose. Amounts are not '
          'converted.',
          style: AppFonts.ibmPlexSans(
            fontSize: 12,
            height: 1.5,
            color: colors.textSecondary,
          ),
        ),
        const SizedBox(height: 12),
        SheetError(_error),
        for (final currency in Currency.supported)
          InkWell(
            key: Key('currency_${currency.code}'),
            onTap: () => _select(currency),
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.brandContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Text(
                          currency.symbol.trim(),
                          style: AppFonts.ibmPlexSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: colors.brand,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          currency.name,
                          style: AppFonts.ibmPlexSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          currency.code,
                          style: AppFonts.ibmPlexSans(
                            fontSize: 11,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (currency == current)
                    Icon(
                      Icons.check_circle_rounded,
                      size: 20,
                      color: colors.brand,
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// One heading and paragraph of an [InfoSheet].
typedef InfoSection = ({String heading, String body});

/// Read-only bottom sheet with a few short paragraphs (help, privacy).
class InfoSheet extends StatelessWidget {
  /// Creates the sheet.
  const InfoSheet({required this.title, required this.sections, super.key});

  /// Heading of the sheet.
  final String title;

  /// Paragraphs, in order.
  final List<InfoSection> sections;

  /// Answers to the questions users actually have about this app.
  static const List<InfoSection> help = [
    (
      heading: 'Where is my data stored?',
      body:
          'Only on this device, in an encrypted database. Nothing is sent to '
          'any server, and the app has no network access.',
    ),
    (
      heading: 'How do I keep a copy or move to another phone?',
      body:
          'Open Backup & Export and create an encrypted backup. The backup is '
          'protected by a passphrase you choose. It cannot be restored '
          'without that passphrase, and the passphrase cannot be recovered.',
    ),
    (
      heading: 'Can I reset a forgotten password?',
      body:
          'No. There is no password reset because there is no server that '
          'could do it. Choose a password you will remember.',
    ),
    (
      heading: 'Are CSV exports protected?',
      body:
          'No. A CSV export is a plain file that is not encrypted. Anyone who '
          'gets the file can read it.',
    ),
  ];

  /// What happens to the user's data.
  static const List<InfoSection> privacy = [
    (
      heading: 'Your data stays on this device',
      body:
          'Everything you enter is stored only on this device, in an '
          'encrypted database.',
    ),
    (
      heading: 'Nothing is sent anywhere',
      body:
          'The app has no network access. Nothing is sent to any server, so '
          'there is also no password reset.',
    ),
    (
      heading: 'Backups and exports',
      body:
          'Files leave the app only when you create and share them yourself. '
          'Backups are encrypted with a passphrase you choose and cannot be '
          'recovered without it. CSV exports are not encrypted.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return SheetFrame(
      title: title,
      children: [
        for (final section in sections) ...[
          Text(
            section.heading,
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            section.body,
            style: AppFonts.ibmPlexSans(
              fontSize: 13,
              height: 1.5,
              color: colors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
        ],
        SheetPrimaryButton(
          label: 'Close',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ],
    );
  }
}
