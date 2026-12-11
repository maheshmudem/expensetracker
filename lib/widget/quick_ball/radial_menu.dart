import 'dart:math' as math;
import 'dart:ui';

import 'package:clock/clock.dart';
import 'package:expensetracker/core/icons/category_icons.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/platform/image_gateway.dart';
import 'package:expensetracker/features/accounts/application/account_providers.dart';
import 'package:expensetracker/features/accounts/domain/account.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/features/templates/application/template_providers.dart';
import 'package:expensetracker/features/templates/domain/template.dart';
import 'package:expensetracker/features/transactions/application/transaction_providers.dart';
import 'package:expensetracker/features/transactions/domain/transaction.dart';
import 'package:expensetracker/presentation/add_expense_screen/add_expense_preset.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

/// Actions fanned out around the Quick Ball on long-press.
enum RadialAction {
  /// Open the Add screen preset to Expense.
  expense,

  /// Open the Add screen preset to Income.
  income,

  /// Open the Add screen preset to Transfer.
  transfer,

  /// Open the Quick Favourites sheet for one-tap templates.
  favourites,

  /// Capture a receipt photo and carry it into the Add screen.
  receipt,
}

/// Computes the screen-space centre of each [RadialAction] fanned along an arc
/// opening away from [side], clamped so every action stays inside the screen.
Map<RadialAction, Offset> computeRadialPositions({
  required Offset anchor,
  required QuickBallSide side,
  required Size screenSize,
  required EdgeInsets padding,
  double radius = 116,
}) {
  const actions = RadialAction.values;
  final startDeg = side == QuickBallSide.right ? 250.0 : -70.0;
  final endDeg = side == QuickBallSide.right ? 110.0 : 70.0;
  final stepDeg = (endDeg - startDeg) / (actions.length - 1);

  final minX = 46.0;
  final maxX = math.max(minX, screenSize.width - 46.0);
  final minY = padding.top + 52.0;
  final maxY = math.max(minY, screenSize.height - padding.bottom - 60.0);

  final verticalExtent = radius * math.sin(70.0 * math.pi / 180.0);
  final minOriginY = minY + verticalExtent;
  final maxOriginY = maxY - verticalExtent;
  final originY = minOriginY <= maxOriginY
      ? anchor.dy.clamp(minOriginY, maxOriginY)
      : (minY + maxY) / 2;

  final positions = <RadialAction, Offset>{};
  for (var i = 0; i < actions.length; i++) {
    final rad = (startDeg + stepDeg * i) * math.pi / 180.0;
    final cx = (anchor.dx + radius * math.cos(rad)).clamp(minX, maxX);
    final cy = (originY + radius * math.sin(rad)).clamp(minY, maxY);
    positions[actions[i]] = Offset(cx, cy);
  }
  return positions;
}

/// Returns the [RadialAction] under [globalPosition], or `null` if the finger
/// is not close enough to any item.
RadialAction? hitTestRadialAction({
  required Offset globalPosition,
  required Offset anchor,
  required QuickBallSide side,
  required Size screenSize,
  required EdgeInsets padding,
  double radius = 116,
  double hitRadius = 44,
}) {
  final positions = computeRadialPositions(
    anchor: anchor,
    side: side,
    screenSize: screenSize,
    padding: padding,
    radius: radius,
  );
  RadialAction? best;
  var bestDistance = hitRadius;
  for (final entry in positions.entries) {
    final distance = (globalPosition - entry.value).distance;
    if (distance <= bestDistance) {
      bestDistance = distance;
      best = entry.key;
    }
  }
  return best;
}

/// Runs the chosen [action] after the radial menu has been closed.
Future<void> executeRadialAction({
  required RadialAction action,
  required BuildContext context,
  required WidgetRef ref,
  required GoRouter? router,
  required ScaffoldMessengerState? messenger,
}) async {
  switch (action) {
    case RadialAction.expense:
      ref
          .read(addExpensePresetProvider.notifier)
          .request(TransactionType.expense);
      router?.go(AppRoutes.addExpenseScreen);
    case RadialAction.income:
      ref
          .read(addExpensePresetProvider.notifier)
          .request(TransactionType.income);
      router?.go(AppRoutes.addExpenseScreen);
    case RadialAction.transfer:
      ref
          .read(addExpensePresetProvider.notifier)
          .request(TransactionType.transfer);
      router?.go(AppRoutes.addExpenseScreen);
    case RadialAction.favourites:
      await showQuickFavouritesSheet(context, router: router);
    case RadialAction.receipt:
      try {
        final picked = await ref
            .read(imageGatewayProvider)
            .pick(ImageOrigin.camera);
        if (picked == null || !context.mounted) return;
        ref
            .read(addExpensePrefillProvider.notifier)
            .request(
              AddExpensePrefill(
                type: TransactionType.expense,
                initialReceipt: picked,
              ),
            );
        router?.go(AppRoutes.addExpenseScreen);
      } on ImageTooLargeException {
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('Receipt photo is too large (2 MB max).'),
            ),
          );
      }
  }
}

/// Full-screen radial pie menu anchored at the Quick Ball's centre.
class RadialMenu extends StatefulWidget {
  /// Creates the radial menu overlay.
  const RadialMenu({
    required this.anchor,
    required this.side,
    required this.highlightedAction,
    required this.onSelect,
    required this.onDismiss,
    super.key,
  });

  /// Screen-space centre of the Quick Ball.
  final Offset anchor;

  /// Edge the Quick Ball is currently resting on.
  final QuickBallSide side;

  /// Action currently hovered by a drag-to-select finger, if any.
  final ValueListenable<RadialAction?> highlightedAction;

  /// Called when an action chip is tapped.
  final ValueChanged<RadialAction> onSelect;

  /// Called when the dimmed backdrop or centre close orb is tapped.
  final VoidCallback onDismiss;

  @override
  State<RadialMenu> createState() => _RadialMenuState();
}

class _RadialMenuState extends State<RadialMenu>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final motion = AppMotion.of(context);
    if (!motion.enabled) {
      _controller.value = 1;
    } else {
      _controller.duration = motion.medium;
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final media = MediaQuery.of(context);
    final positions = computeRadialPositions(
      anchor: widget.anchor,
      side: widget.side,
      screenSize: media.size,
      padding: media.padding,
    );

    final spring = CurvedAnimation(
      parent: _controller,
      curve: motion.enabled ? AppMotion.spring : Curves.linear,
    );
    final backdropCurve = CurvedAnimation(
      parent: _controller,
      curve: AppMotion.standard,
    );

    return Material(
      type: MaterialType.transparency,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final backdropT = backdropCurve.value.clamp(0.0, 1.0);
          final springT = spring.value;
          final opacityT = _controller.value.clamp(0.0, 1.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              // Dimmed blurred backdrop
              GestureDetector(
                key: const Key('radial_menu_backdrop'),
                behavior: HitTestBehavior.opaque,
                onTap: widget.onDismiss,
                child: BackdropFilter(
                  filter: ImageFilter.blur(
                    sigmaX: 8 * backdropT,
                    sigmaY: 8 * backdropT,
                  ),
                  child: ColoredBox(
                    color: colors.scrim.withValues(
                      alpha: colors.scrim.a * backdropT,
                    ),
                  ),
                ),
              ),

              // Centre close orb at the Quick Ball's anchor
              Positioned(
                left: widget.anchor.dx - 28,
                top: widget.anchor.dy - 28,
                child: Semantics(
                  label: 'Close quick menu',
                  button: true,
                  child: GestureDetector(
                    key: const Key('radial_menu_close'),
                    onTap: widget.onDismiss,
                    child: Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.surfaceRaised,
                        border: Border.all(color: colors.outline),
                        boxShadow: [
                          BoxShadow(
                            color: colors.shadow,
                            blurRadius: 16,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Icon(
                        Icons.close_rounded,
                        size: 26,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                ),
              ),

              // 5 fanned radial actions
              ValueListenableBuilder<RadialAction?>(
                valueListenable: widget.highlightedAction,
                builder: (context, highlighted, _) {
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      for (final action in RadialAction.values)
                        _buildRadialChip(
                          context: context,
                          colors: colors,
                          motion: motion,
                          action: action,
                          target: positions[action]!,
                          springT: springT,
                          opacityT: opacityT,
                          highlighted: highlighted == action,
                        ),
                    ],
                  );
                },
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRadialChip({
    required BuildContext context,
    required AppColors colors,
    required AppMotion motion,
    required RadialAction action,
    required Offset target,
    required double springT,
    required double opacityT,
    required bool highlighted,
  }) {
    final spec = _RadialActionSpec.of(action, colors);
    final current = Offset.lerp(widget.anchor, target, springT)!;
    const chipWidth = 84.0;
    const circleSize = 50.0;
    final circleTopOffset = circleSize / 2;

    final solidBg = highlighted
        ? spec.tint
        : Color.alphaBlend(spec.tint.withValues(alpha: 0.16), colors.surface);
    final highlightedFg =
        ThemeData.estimateBrightnessForColor(spec.tint) == Brightness.dark
        ? colors.onBrand
        : colors.background;
    final iconColor = highlighted ? highlightedFg : spec.tint;

    return Positioned(
      left: current.dx - chipWidth / 2,
      top: current.dy - circleTopOffset,
      width: chipWidth,
      child: Opacity(
        opacity: opacityT,
        child: Transform.scale(
          scale: springT.clamp(0.0, 1.15),
          child: Semantics(
            button: true,
            label: spec.label,
            selected: highlighted,
            child: GestureDetector(
              key: spec.key,
              behavior: HitTestBehavior.opaque,
              onTap: () => widget.onSelect(action),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedScale(
                    scale: highlighted ? 1.18 : 1.0,
                    duration: motion.fast,
                    curve: AppMotion.overshoot,
                    child: AnimatedContainer(
                      duration: motion.fast,
                      width: circleSize,
                      height: circleSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: solidBg,
                        border: Border.all(
                          color: highlighted
                              ? colors.onBrand.withValues(alpha: 0.7)
                              : spec.tint.withValues(alpha: 0.45),
                          width: highlighted ? 2 : 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: highlighted
                                ? spec.tint.withValues(alpha: 0.45)
                                : colors.shadow,
                            blurRadius: highlighted ? 18 : 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Icon(spec.icon, size: 22, color: iconColor),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: highlighted ? spec.tint : colors.surfaceRaised,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: highlighted ? spec.tint : colors.outlineMuted,
                      ),
                    ),
                    child: Text(
                      spec.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: highlighted ? highlightedFg : colors.textPrimary,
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
}

class _RadialActionSpec {
  const _RadialActionSpec({
    required this.key,
    required this.label,
    required this.icon,
    required this.tint,
  });

  final Key key;
  final String label;
  final IconData icon;
  final Color tint;

  static _RadialActionSpec of(RadialAction action, AppColors colors) {
    return switch (action) {
      RadialAction.expense => _RadialActionSpec(
        key: const Key('radial_expense'),
        label: 'Expense',
        icon: Icons.arrow_upward_rounded,
        tint: colors.danger,
      ),
      RadialAction.income => _RadialActionSpec(
        key: const Key('radial_income'),
        label: 'Income',
        icon: Icons.arrow_downward_rounded,
        tint: colors.success,
      ),
      RadialAction.transfer => _RadialActionSpec(
        key: const Key('radial_transfer'),
        label: 'Transfer',
        icon: Icons.swap_horiz_rounded,
        tint: colors.info,
      ),
      RadialAction.favourites => _RadialActionSpec(
        key: const Key('radial_favourites'),
        label: 'Favourites',
        icon: Icons.star_rounded,
        tint: colors.warning,
      ),
      RadialAction.receipt => _RadialActionSpec(
        key: const Key('radial_receipt'),
        label: 'Receipt',
        icon: Icons.camera_alt_rounded,
        tint: colors.brand,
      ),
    };
  }
}

/// Opens the Quick Favourites bottom sheet listing saved one-tap templates.
Future<void> showQuickFavouritesSheet(
  BuildContext context, {
  GoRouter? router,
}) {
  final effectiveRouter = router ?? GoRouter.maybeOf(context);
  return showModalBottomSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _QuickFavouritesSheet(router: effectiveRouter),
  );
}

class _QuickFavouritesSheet extends ConsumerStatefulWidget {
  const _QuickFavouritesSheet({this.router});

  final GoRouter? router;

  @override
  ConsumerState<_QuickFavouritesSheet> createState() =>
      _QuickFavouritesSheetState();
}

class _QuickFavouritesSheetState extends ConsumerState<_QuickFavouritesSheet> {
  bool _applying = false;

  void _openManage() {
    final router = widget.router ?? GoRouter.maybeOf(context);
    Navigator.of(context).pop();
    router?.push(AppRoutes.templatesScreen);
  }

  Future<void> _applyTemplate(
    TransactionTemplate template,
    List<Account> accounts,
  ) async {
    if (_applying) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    final router = widget.router ?? GoRouter.maybeOf(context);

    final fallbackAccountId = accounts.isEmpty
        ? null
        : accounts
              .firstWhere((a) => a.isDefault, orElse: () => accounts.first)
              .id;

    final draft = template.amountMinor != null && fallbackAccountId != null
        ? template.toDraft(
            occurredAt: clock.now(),
            fallbackAccountId: fallbackAccountId,
          )
        : null;

    if (draft != null) {
      setState(() => _applying = true);
      final result = await ref
          .read(transactionRepositoryProvider)
          .create(draft);
      if (!mounted) return;
      if (result.failureOrNull case final failure?) {
        setState(() => _applying = false);
        ref.read(hapticsProvider).warning();
        messenger
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(failure.message)));
        return;
      }
      await ref.read(templateRepositoryProvider).markUsed(template.id);
      ref.read(hapticsProvider).success();
      if (!mounted) return;
      Navigator.of(context).pop();
      messenger
        ?..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('${template.name} added')));
      return;
    }

    // Template asks for an amount or lacks required fields: prefill Add screen.
    ref.read(hapticsProvider).selection();
    ref
        .read(addExpensePrefillProvider.notifier)
        .request(
          AddExpensePrefill(
            type: template.type,
            amountMinor: template.amountMinor,
            categoryId: template.categoryId,
            accountId: template.accountId,
            transferAccountId: template.transferAccountId,
            merchant: template.merchant,
            note: template.note,
          ),
        );
    Navigator.of(context).pop();
    router?.go(AppRoutes.addExpenseScreen);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final templatesAsync = ref.watch(templatesProvider);
    final accounts = ref.watch(accountsProvider).value ?? const <Account>[];
    final money = ref.watch(moneyFormatterProvider);

    return Material(
      color: colors.surface,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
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
              const SizedBox(height: 14),
              Row(
                children: [
                  Text(
                    'Favourites',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    key: const Key('quick_favourites_manage'),
                    onPressed: _openManage,
                    style: TextButton.styleFrom(foregroundColor: colors.brand),
                    child: Text(
                      'Manage',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              templatesAsync.when(
                loading: () => const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                ),
                error: (_, _) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Text(
                    'Could not load favourites.',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
                data: (templates) {
                  if (templates.isEmpty) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                color: colors.warningContainer,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.star_outline_rounded,
                                color: colors.warning,
                                size: 24,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No favourites yet',
                              style: AppFonts.ibmPlexSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Save frequent purchases for one-tap entry.',
                              style: AppFonts.ibmPlexSans(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: _openManage,
                              style: FilledButton.styleFrom(
                                backgroundColor: colors.brandStrong,
                                foregroundColor: colors.onBrand,
                              ),
                              child: const Text('Manage favourites'),
                            ),
                          ],
                        ),
                      ),
                    );
                  }

                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: templates.length,
                      separatorBuilder: (_, _) =>
                          Divider(height: 1, color: colors.outlineMuted),
                      itemBuilder: (context, index) {
                        final template = templates[index];
                        final icon = template.type == TransactionType.transfer
                            ? Icons.swap_horiz_rounded
                            : CategoryIcons.of(template.iconKey);
                        final subtitleParts = <String>[
                          if (template.categoryName != null)
                            template.categoryName!
                          else
                            template.type.label,
                          if (template.merchant case final m?
                              when m.trim().isNotEmpty)
                            m.trim(),
                        ];
                        return ListTile(
                          key: ValueKey('quick_favourite_${template.id}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          leading: Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: template.color.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(icon, size: 20, color: template.color),
                          ),
                          title: Text(
                            template.name,
                            style: AppFonts.ibmPlexSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          subtitle: Text(
                            subtitleParts.join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          ),
                          trailing: template.amountMinor != null
                              ? Text(
                                  money.format(template.amountMinor!),
                                  style: AppFonts.ibmPlexSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: colors.textPrimary,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                )
                              : Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: colors.surfaceMuted,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    'Ask amount',
                                    style: AppFonts.ibmPlexSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: colors.textSecondary,
                                    ),
                                  ),
                                ),
                          onTap: _applying
                              ? null
                              : () => _applyTemplate(template, accounts),
                        );
                      },
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
