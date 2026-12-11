import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/widget/pin_pad.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Shown instead of the app while the app lock is engaged.
///
/// Supports unlocking with PIN (when configured), biometrics (when enabled),
/// and the account password (always available as fallback). Prompts for
/// biometrics once on entry when biometric unlock is enabled. The router
/// leaves this screen as soon as the auth state becomes [AuthStatus.unlocked].
class LockScreen extends ConsumerStatefulWidget {
  /// Creates the lock screen.
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _passwordController = TextEditingController();
  final _pinController = PinPadController();
  bool _usePassword = false;
  bool _obscure = true;
  bool _busy = false;
  bool _biometricAttempted = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybeAutoBiometric());
  }

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  void _maybeAutoBiometric() {
    if (_biometricAttempted || !mounted) return;
    final settings = ref.read(settingsProvider).value;
    if (settings == null) return;
    _biometricAttempted = true;
    if (settings.biometricEnabled) {
      _biometric();
    }
  }

  Future<void> _biometric() async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .unlockWithBiometric();
    if (!mounted) return;
    if (result.isOk) {
      ref.read(hapticsProvider).success();
      setState(() => _busy = false);
    } else {
      setState(() {
        _busy = false;
        _error = result.failureOrNull?.message;
      });
    }
  }

  Future<void> _submitPin(String pin) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .unlockWithPin(pin);
    if (!mounted) return;
    if (result.isOk) {
      ref.read(hapticsProvider).success();
      setState(() => _busy = false);
    } else {
      setState(() {
        _busy = false;
        _error = result.failureOrNull?.message;
      });
      _pinController.shake();
    }
  }

  Future<void> _submitPassword() async {
    if (_busy || _passwordController.text.isEmpty) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .unlockWithPassword(_passwordController.text);
    if (!mounted) return;
    if (result.isOk) {
      ref.read(hapticsProvider).success();
      setState(() => _busy = false);
    } else {
      ref.read(hapticsProvider).warning();
      setState(() {
        _busy = false;
        _error = result.failureOrNull?.message;
      });
    }
  }

  String _firstName(UserProfile? user) {
    final name = user?.displayName.trim() ?? '';
    if (name.isEmpty) return '';
    return name.split(RegExp(r'\s+')).first;
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final user = ref.watch(userProvider).value;
    final hasPinAsync = ref.watch(hasPinProvider);
    final hasPin = hasPinAsync.value ?? false;
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final biometricEnabled = settings.biometricEnabled;

    ref.listen(settingsProvider, (_, next) {
      if (!_biometricAttempted && next.hasValue) {
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => _maybeAutoBiometric(),
        );
      }
    });

    final firstName = _firstName(user);
    final greeting = firstName.isEmpty
        ? 'Welcome back'
        : 'Welcome back, $firstName';
    final showPinMode = hasPin && !_usePassword;
    final waitingForPinState = hasPinAsync.isLoading && !hasPinAsync.hasValue;

    return Scaffold(
      backgroundColor: colors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildAvatar(colors, user),
                  const SizedBox(height: 18),
                  Text(
                    greeting,
                    textAlign: TextAlign.center,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    showPinMode
                        ? 'Enter your PIN to unlock'
                        : 'Enter your password to unlock',
                    textAlign: TextAlign.center,
                    style: AppFonts.ibmPlexSans(
                      fontSize: 14,
                      color: colors.textSecondary,
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: colors.dangerContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: colors.danger,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  if (waitingForPinState)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 48),
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: colors.brand,
                        ),
                      ),
                    )
                  else if (showPinMode)
                    _buildPinSection(colors, biometricEnabled: biometricEnabled)
                  else
                    _buildPasswordSection(
                      colors,
                      hasPin: hasPin,
                      biometricEnabled: biometricEnabled,
                    ),
                  const SizedBox(height: 16),
                  TextButton(
                    key: const Key('lock_sign_out'),
                    onPressed: _busy
                        ? null
                        : () => ref
                              .read(authControllerProvider.notifier)
                              .signOut(),
                    child: Text(
                      'Sign Out',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: colors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(AppColors colors, UserProfile? user) {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(
            color: colors.brandContainer,
            shape: BoxShape.circle,
            border: Border.all(
              color: colors.brand.withValues(alpha: 0.25),
              width: 2,
            ),
          ),
          alignment: Alignment.center,
          child: user == null
              ? Icon(Icons.lock_rounded, color: colors.brand, size: 32)
              : Text(
                  user.initials,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    color: colors.brand,
                  ),
                ),
        ),
        Positioned(
          right: -2,
          bottom: -2,
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: colors.brandStrong,
              shape: BoxShape.circle,
              border: Border.all(color: colors.background, width: 2.5),
            ),
            child: Icon(Icons.lock_rounded, size: 14, color: colors.onBrand),
          ),
        ),
      ],
    );
  }

  Widget _buildPinSection(AppColors colors, {required bool biometricEnabled}) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        PinPad(
          controller: _pinController,
          enabled: !_busy,
          submitLabel: 'Unlock',
          onBiometric: biometricEnabled ? _biometric : null,
          onChanged: (value) {
            if (value.isNotEmpty && _error != null) {
              setState(() => _error = null);
            }
          },
          onSubmit: _submitPin,
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: _busy
              ? null
              : () => setState(() {
                  _usePassword = true;
                  _error = null;
                }),
          child: Text(
            'Use password instead',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.brand,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPasswordSection(
    AppColors colors, {
    required bool hasPin,
    required bool biometricEnabled,
  }) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          key: const Key('lock_password_field'),
          controller: _passwordController,
          obscureText: _obscure,
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submitPassword(),
          style: AppFonts.ibmPlexSans(fontSize: 14, color: colors.textPrimary),
          decoration: InputDecoration(
            hintText: 'Password',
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
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _busy ? null : _submitPassword,
            style: ElevatedButton.styleFrom(
              backgroundColor: colors.brandStrong,
              foregroundColor: colors.onBrand,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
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
                    'Unlock with password',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
          ),
        ),
        if (biometricEnabled) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            height: 48,
            child: OutlinedButton.icon(
              onPressed: _busy ? null : _biometric,
              icon: const Icon(Icons.fingerprint_rounded),
              label: Text(
                'Unlock with biometrics',
                style: AppFonts.ibmPlexSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: colors.brand,
                side: BorderSide(color: colors.outline),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ),
        ],
        if (hasPin) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: _busy
                ? null
                : () {
                    _passwordController.clear();
                    setState(() {
                      _usePassword = false;
                      _error = null;
                    });
                  },
            child: Text(
              'Use PIN instead',
              style: AppFonts.ibmPlexSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: colors.brand,
              ),
            ),
          ),
        ],
      ],
    );
  }
}
