import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Formats [minor] for display; defaults to [MoneyFormatter.format].
typedef MoneyFormat = String Function(MoneyFormatter formatter, int minor);

/// An amount that counts up or down to its new value.
///
/// The first build shows [minor] directly; later changes animate from the
/// previous value over `AppMotion.long`. In privacy mode (`hideAmounts`) the
/// masked text is shown with no animation. Under reduced motion the value
/// jumps straight to the new amount.
class AnimatedMoney extends ConsumerWidget {
  /// Creates an animated amount.
  const AnimatedMoney({
    required this.minor,
    this.style,
    this.formatter,
    this.format,
    this.textKey,
    this.builder,
    this.textAlign,
    this.maxLines = 1,
    this.overflow = TextOverflow.ellipsis,
    super.key,
  });

  /// Amount in minor units.
  final int minor;

  /// Text style (ignored when [builder] is set).
  final TextStyle? style;

  /// Formatter override; defaults to `moneyFormatterProvider`.
  final MoneyFormatter? formatter;

  /// How to turn the amount into text (for example `formatWhole`).
  final MoneyFormat? format;

  /// Optional key attached to the inner [Text] widget.
  final Key? textKey;

  /// Optional custom renderer (for example a two-size [RichText]).
  final Widget Function(BuildContext context, String formatted)? builder;

  /// Text alignment.
  final TextAlign? textAlign;

  /// Maximum lines.
  final int? maxLines;

  /// Overflow behaviour.
  final TextOverflow? overflow;

  static String _defaultFormat(MoneyFormatter f, int minor) => f.format(minor);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final MoneyFormatter money = formatter ?? ref.watch(moneyFormatterProvider);
    final render = format ?? _defaultFormat;

    Widget content(BuildContext ctx, int value) {
      final formatted = render(money, value);
      final custom = builder;
      if (custom != null) return custom(ctx, formatted);
      return Text(
        formatted,
        key: textKey,
        style: style,
        textAlign: textAlign,
        maxLines: maxLines,
        overflow: overflow,
      );
    }

    final motion = AppMotion.of(context);
    if (money.obscured || !motion.enabled) return content(context, minor);

    final target = minor.toDouble();
    return TweenAnimationBuilder<double>(
      // First build: begin == end, so nothing animates until the value changes.
      tween: Tween<double>(begin: target, end: target),
      duration: motion.long,
      curve: AppMotion.standard,
      builder: (ctx, value, _) => content(ctx, value.round()),
    );
  }
}
