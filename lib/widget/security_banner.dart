import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/widget/banner_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the user has dismissed the device-integrity warning for this
/// session.
final securityBannerDismissedProvider =
    NotifierProvider<SecurityBannerDismissed, bool>(
      SecurityBannerDismissed.new,
    );

/// Session-scoped dismissal state for [SecurityBanner].
class SecurityBannerDismissed extends Notifier<bool> {
  @override
  bool build() => false;

  /// Hides the warning banner for the remainder of this session.
  void dismiss() => state = true;
}

/// Non-blocking warning shown when the device appears rooted or jailbroken.
///
/// Renders nothing on uncompromised devices, while the check is pending, or
/// once dismissed for the current session.
class SecurityBanner extends ConsumerWidget {
  /// Creates the banner.
  const SecurityBanner({this.padding = EdgeInsets.zero, super.key});

  /// Outer padding applied only when the banner is visible.
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final compromised = ref.watch(deviceCompromisedProvider).value == true;
    final dismissed = ref.watch(securityBannerDismissedProvider);
    if (!compromised || dismissed) return const SizedBox.shrink();

    return Padding(
      padding: padding,
      child: BannerCard(
        key: const Key('security_compromised_banner'),
        icon: Icons.gpp_maybe_rounded,
        title: 'Device security notice',
        message:
            'This device appears to be rooted or jailbroken. Other apps may '
            'be able to read sensitive data or bypass screen locks.',
        tone: BannerTone.warning,
        onDismiss: () =>
            ref.read(securityBannerDismissedProvider.notifier).dismiss(),
      ),
    );
  }
}
