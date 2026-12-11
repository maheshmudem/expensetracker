import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum _PinSetupStep { password, enterPin, confirmPin }

/// Three-step bottom sheet for setting or changing the unlock PIN:
/// 1. Verify current account password
/// 2. Choose a 4–6 digit PIN
/// 3. Confirm the new PIN and save
class PinSetupSheet extends ConsumerStatefulWidget {
  /// Creates the PIN setup sheet.
  const PinSetupSheet({this.isChanging = false, super.key});

  /// Whether an existing PIN is being replaced.
  final bool isChanging;

  @override
  ConsumerState<PinSetupSheet> createState() => _PinSetupSheetState();
}

class _PinSetupSheetState extends ConsumerState<PinSetupSheet> {
  final _passwordController = TextEditingController();
  final _enterPinController = PinPadController();
  final _confirmPinController = PinPadController();

  _PinSetupStep _step = _PinSetupStep.password;
  String _verifiedPassword = '';
  String _newPin = '';
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    _verifiedPassword = '';
    _newPin = '';
    super.dispose();
  }

  Future<void> _verifyPassword() async {
    if (_busy) return;
    final password = _passwordController.text;
    if (password.isEmpty) {
      setState(() => _error = 'Password is required.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authRepositoryProvider)
        .verifyPassword(password);
    if (!mounted) return;
    if (result.isOk) {
      ref.read(hapticsProvider).light();
      setState(() {
        _busy = false;
        _verifiedPassword = password;
        _step = _PinSetupStep.enterPin;
      });
    } else {
      ref.read(hapticsProvider).warning();
      setState(() {
        _busy = false;
        _error = result.failureOrNull?.message;
      });
    }
  }

  void _handleNewPin(String pin) {
    final problem = AuthRules.validatePin(pin);
    if (problem != null) {
      setState(() => _error = problem);
      _enterPinController.shake();
      return;
    }
    ref.read(hapticsProvider).light();
    setState(() {
      _newPin = pin;
      _error = null;
      _step = _PinSetupStep.confirmPin;
    });
  }

  Future<void> _handleConfirmPin(String pin) async {
    if (_busy) return;
    if (pin != _newPin) {
      setState(() => _error = 'PINs do not match. Try again.');
      _confirmPinController.shake();
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authRepositoryProvider)
        .setPin(currentPassword: _verifiedPassword, pin: pin);
    if (!mounted) return;
    if (result.isOk) {
      ref.read(hapticsProvider).success();
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = result.failureOrNull?.message;
      });
      _confirmPinController.shake();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final media = MediaQuery.of(context);
    final stepNumber = switch (_step) {
      _PinSetupStep.password => 1,
      _PinSetupStep.enterPin => 2,
      _PinSetupStep.confirmPin => 3,
    };
    final title = switch (_step) {
      _PinSetupStep.password =>
        widget.isChanging ? 'Change PIN' : 'Set up unlock PIN',
      _PinSetupStep.enterPin =>
        widget.isChanging ? 'Enter new PIN' : 'Choose a PIN',
      _PinSetupStep.confirmPin => 'Confirm PIN',
    };
    final subtitle = switch (_step) {
      _PinSetupStep.password => 'Enter your account password to continue.',
      _PinSetupStep.enterPin =>
        'Use ${AuthRules.minPinLength} to ${AuthRules.maxPinLength} digits. '
            'Avoid repeated digits or simple sequences.',
      _PinSetupStep.confirmPin => 'Enter your new PIN again to confirm.',
    };

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: media.size.height - media.padding.top - 24,
      ),
      child: Material(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        clipBehavior: Clip.antiAlias,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            24,
            16,
            24,
            media.viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                'STEP $stepNumber OF 3',
                style: AppFonts.ibmPlexSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.9,
                  color: colors.brand,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                title,
                style: AppFonts.ibmPlexSans(
                  fontSize: 19,
                  fontWeight: FontWeight.w700,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                subtitle,
                style: AppFonts.ibmPlexSans(
                  fontSize: 13,
                  color: colors.textSecondary,
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: colors.dangerContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _error!,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: colors.danger,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 20),
              switch (_step) {
                _PinSetupStep.password => _buildPasswordStep(colors),
                _PinSetupStep.enterPin => Center(
                  child: PinPad(
                    key: const ValueKey('pin_setup_enter'),
                    controller: _enterPinController,
                    enabled: !_busy,
                    submitLabel: 'Continue',
                    onChanged: (value) {
                      if (value.isNotEmpty && _error != null) {
                        setState(() => _error = null);
                      }
                    },
                    onSubmit: _handleNewPin,
                  ),
                ),
                _PinSetupStep.confirmPin => Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Center(
                      child: PinPad(
                        key: const ValueKey('pin_setup_confirm'),
                        controller: _confirmPinController,
                        enabled: !_busy,
                        submitLabel: 'Save PIN',
                        onChanged: (value) {
                          if (value.isNotEmpty && _error != null) {
                            setState(() => _error = null);
                          }
                        },
                        onSubmit: _handleConfirmPin,
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => setState(() {
                              _newPin = '';
                              _error = null;
                              _step = _PinSetupStep.enterPin;
                            }),
                      child: Text(
                        'Choose a different PIN',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              },
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPasswordStep(AppColors colors) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const Key('pin_setup_password_field'),
          controller: _passwordController,
          obscureText: _obscure,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _verifyPassword(),
          style: AppFonts.ibmPlexSans(fontSize: 14, color: colors.textPrimary),
          decoration: InputDecoration(
            hintText: 'Current password',
            prefixIcon: Icon(
              Icons.lock_outline_rounded,
              color: colors.textSecondary,
            ),
            suffixIcon: IconButton(
              icon: Icon(
                _obscure
                    ? Icons.visibility_outlined
                    : Icons.visibility_off_outlined,
                color: colors.textSecondary,
              ),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        const SizedBox(height: 16),
        SizedBox(
          height: 48,
          child: ElevatedButton(
            key: const Key('pin_setup_continue_button'),
            onPressed: _busy ? null : _verifyPassword,
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.brandStrong,
              foregroundColor: colors.onBrand,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _busy
                ? SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: colors.onBrand,
                    ),
                  )
                : Text(
                    'Continue',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
