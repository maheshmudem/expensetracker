import 'dart:math' as math;

import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Imperatively clears or shakes a [PinPad].
class PinPadController {
  VoidCallback? _onClear;
  VoidCallback? _onShake;

  /// Clears all entered digits without playing the error shake.
  void clear() => _onClear?.call();

  /// Plays the horizontal error shake, triggers warning haptics, and clears
  /// all entered digits.
  void shake() => _onShake?.call();

  void _attach({required VoidCallback onClear, required VoidCallback onShake}) {
    _onClear = onClear;
    _onShake = onShake;
  }

  void _detach() {
    _onClear = null;
    _onShake = null;
  }
}

/// Reusable numeric PIN entry pad with animated dot indicators and shake
/// feedback on errors.
class PinPad extends ConsumerStatefulWidget {
  /// Creates a PIN pad.
  const PinPad({
    required this.onSubmit,
    this.controller,
    this.minLength = AuthRules.minPinLength,
    this.maxLength = AuthRules.maxPinLength,
    this.fixedLength,
    this.enabled = true,
    this.submitLabel = 'Unlock',
    this.onBiometric,
    this.onChanged,
    super.key,
  }) : assert(minLength > 0, 'minLength must be positive'),
       assert(maxLength >= minLength, 'maxLength must be >= minLength'),
       assert(
         fixedLength == null || fixedLength > 0,
         'fixedLength must be positive',
       );

  /// Called when the user submits the entered PIN.
  ///
  /// When [fixedLength] is set, this fires automatically as soon as that many
  /// digits are entered. Otherwise, it fires when the user taps the submit
  /// button with at least [minLength] digits entered.
  final ValueChanged<String> onSubmit;

  /// Optional controller for clearing digits or playing the error shake.
  final PinPadController? controller;

  /// Minimum number of digits required before submitting.
  final int minLength;

  /// Maximum number of digits accepted when [fixedLength] is `null`.
  final int maxLength;

  /// If set, displays exactly [fixedLength] dots and auto-submits when filled.
  final int? fixedLength;

  /// Whether keypad input is currently accepted.
  final bool enabled;

  /// Label for the submit button shown when [fixedLength] is `null`.
  final String submitLabel;

  /// Optional biometric unlock callback; renders a fingerprint button in the
  /// bottom-left keypad slot when provided.
  final VoidCallback? onBiometric;

  /// Optional callback fired whenever the entered digits change.
  final ValueChanged<String>? onChanged;

  @override
  ConsumerState<PinPad> createState() => _PinPadState();
}

class _PinPadState extends ConsumerState<PinPad>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shakeController;
  String _digits = '';

  int get _effectiveMin => widget.fixedLength ?? widget.minLength;
  int get _effectiveMax => widget.fixedLength ?? widget.maxLength;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    widget.controller?._attach(onClear: _clear, onShake: _shake);
  }

  @override
  void didUpdateWidget(covariant PinPad oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._detach();
      widget.controller?._attach(onClear: _clear, onShake: _shake);
    }
  }

  @override
  void dispose() {
    widget.controller?._detach();
    _shakeController.dispose();
    super.dispose();
  }

  void _clear() {
    if (!mounted) return;
    if (_digits.isEmpty) return;
    setState(() => _digits = '');
    widget.onChanged?.call('');
  }

  void _shake() {
    if (!mounted) return;
    ref.read(hapticsProvider).warning();
    if (_digits.isNotEmpty) {
      setState(() => _digits = '');
      widget.onChanged?.call('');
    }
    final motion = AppMotion.of(context);
    if (motion.enabled) {
      _shakeController
        ..duration = motion.medium
        ..forward(from: 0);
    } else {
      _shakeController.value = 0;
    }
  }

  void _addDigit(String digit) {
    if (!widget.enabled || _digits.length >= _effectiveMax) return;
    ref.read(hapticsProvider).selection();
    final next = '$_digits$digit';
    setState(() => _digits = next);
    widget.onChanged?.call(next);
    if (widget.fixedLength != null && next.length == widget.fixedLength) {
      widget.onSubmit(next);
    }
  }

  void _backspace() {
    if (!widget.enabled || _digits.isEmpty) return;
    ref.read(hapticsProvider).selection();
    final next = _digits.substring(0, _digits.length - 1);
    setState(() => _digits = next);
    widget.onChanged?.call(next);
  }

  void _submit() {
    if (!widget.enabled || _digits.length < _effectiveMin) return;
    widget.onSubmit(_digits);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final canSubmit = widget.enabled && _digits.length >= _effectiveMin;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: '${_digits.length} of $_effectiveMax digits entered',
          child: AnimatedBuilder(
            animation: _shakeController,
            builder: (context, child) {
              final t = _shakeController.value;
              final dx = _shakeController.isAnimating
                  ? math.sin(t * math.pi * 6) * (1 - t) * 14
                  : 0.0;
              return Transform.translate(offset: Offset(dx, 0), child: child);
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(_effectiveMax, (index) {
                final filled = index < _digits.length;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: AnimatedScale(
                    scale: filled ? 1.15 : 1.0,
                    duration: motion.fast,
                    curve: AppMotion.overshoot,
                    child: AnimatedContainer(
                      duration: motion.fast,
                      curve: AppMotion.standard,
                      width: 14,
                      height: 14,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: filled ? colors.brand : Colors.transparent,
                        border: Border.all(
                          color: filled ? colors.brand : colors.outline,
                          width: 1.8,
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
        const SizedBox(height: 24),
        SizedBox(
          width: 248,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _digitRow(const ['1', '2', '3']),
              const SizedBox(height: 12),
              _digitRow(const ['4', '5', '6']),
              const SizedBox(height: 12),
              _digitRow(const ['7', '8', '9']),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (widget.onBiometric != null)
                    _actionKey(
                      key: const Key('pin_biometric'),
                      icon: Icons.fingerprint_rounded,
                      tooltip: 'Unlock with biometrics',
                      color: colors.brand,
                      onTap: widget.enabled ? widget.onBiometric : null,
                    )
                  else
                    const SizedBox(width: 66, height: 66),
                  _digitKey('0'),
                  _actionKey(
                    key: const Key('pin_backspace'),
                    icon: Icons.backspace_outlined,
                    tooltip: 'Backspace',
                    color: colors.textSecondary,
                    onTap: widget.enabled && _digits.isNotEmpty
                        ? _backspace
                        : null,
                  ),
                ],
              ),
            ],
          ),
        ),
        if (widget.fixedLength == null) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: 248,
            height: 48,
            child: ElevatedButton(
              key: const Key('pin_submit'),
              onPressed: canSubmit ? _submit : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: colors.brandStrong,
                foregroundColor: colors.onBrand,
                disabledBackgroundColor: colors.surfaceMuted,
                disabledForegroundColor: colors.textTertiary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                widget.submitLabel,
                style: AppFonts.ibmPlexSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _digitRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [for (final digit in digits) _digitKey(digit)],
    );
  }

  Widget _digitKey(String digit) {
    final colors = context.colors;
    return SizedBox(
      width: 66,
      height: 66,
      child: Material(
        color: colors.surfaceMuted,
        shape: CircleBorder(side: BorderSide(color: colors.outline)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('pin_key_$digit'),
          onTap: widget.enabled ? () => _addDigit(digit) : null,
          customBorder: const CircleBorder(),
          child: Center(
            child: Text(
              digit,
              style: AppFonts.ibmPlexSans(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: widget.enabled
                    ? colors.textPrimary
                    : colors.textTertiary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _actionKey({
    required Key key,
    required IconData icon,
    required String tooltip,
    required Color color,
    required VoidCallback? onTap,
  }) {
    final colors = context.colors;
    return SizedBox(
      width: 66,
      height: 66,
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: Colors.transparent,
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: onTap,
            customBorder: const CircleBorder(),
            child: Center(
              child: Icon(
                icon,
                size: 26,
                color: onTap != null ? color : colors.textTertiary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
