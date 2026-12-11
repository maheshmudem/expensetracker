import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Theme (System / Light / Dark with live preview) and Quick Ball preferences.
class AppearanceSettingsScreen extends ConsumerStatefulWidget {
  /// Creates the appearance settings screen.
  const AppearanceSettingsScreen({super.key});

  @override
  ConsumerState<AppearanceSettingsScreen> createState() =>
      _AppearanceSettingsScreenState();
}

class _AppearanceSettingsScreenState
    extends ConsumerState<AppearanceSettingsScreen> {
  void _showSnack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _selectThemeMode(AppThemeMode mode) async {
    ref.read(hapticsProvider).selection();
    final result = await ref
        .read(settingsRepositoryProvider)
        .setThemeMode(mode);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
    }
  }

  Future<void> _setQuickBallEnabled(bool enabled) async {
    ref.read(hapticsProvider).selection();
    final result = await ref
        .read(settingsRepositoryProvider)
        .setQuickBallEnabled(enabled: enabled);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
    }
  }

  Future<void> _resetQuickBallPosition() async {
    ref.read(hapticsProvider).light();
    final result = await ref
        .read(settingsRepositoryProvider)
        .setQuickBallPosition(QuickBallSide.right, 700);
    if (result.failureOrNull case final failure?) {
      _showSnack(failure.message);
      return;
    }
    _showSnack('Quick Ball position reset');
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;

    return Scaffold(
      backgroundColor: colors.background,
      appBar: AppBar(title: const Text('Appearance')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          _sectionLabel(colors, 'Theme'),
          const SizedBox(height: 8),
          _ThemeLivePreview(
            colors: colors,
            motion: motion,
            quickBallEnabled: settings.quickBallEnabled,
            quickBallSide: settings.quickBallSide,
          ),
          const SizedBox(height: 12),
          _card(
            colors,
            children: [
              _themeOption(
                colors,
                key: const Key('appearance_theme_system'),
                icon: Icons.brightness_auto_rounded,
                title: 'System',
                subtitle: 'Follow your device light and dark schedule',
                selected: settings.themeMode == AppThemeMode.system,
                onTap: () => _selectThemeMode(AppThemeMode.system),
              ),
              _divider(colors),
              _themeOption(
                colors,
                key: const Key('appearance_theme_light'),
                icon: Icons.light_mode_rounded,
                title: 'Light',
                subtitle: 'Crisp white cards with emerald accents',
                selected: settings.themeMode == AppThemeMode.light,
                onTap: () => _selectThemeMode(AppThemeMode.light),
              ),
              _divider(colors),
              _themeOption(
                colors,
                key: const Key('appearance_theme_dark'),
                icon: Icons.dark_mode_rounded,
                title: 'Dark',
                subtitle: 'Deep green-black surfaces, easy on the eyes',
                selected: settings.themeMode == AppThemeMode.dark,
                onTap: () => _selectThemeMode(AppThemeMode.dark),
              ),
            ],
          ),
          const SizedBox(height: 24),
          _sectionLabel(colors, 'Quick Ball'),
          const SizedBox(height: 8),
          _card(
            colors,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Row(
                  children: [
                    _iconBox(colors, Icons.add_circle_outline_rounded),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Floating Quick Ball',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Quick shortcut floating over your tabs',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Switch(
                      key: const Key('appearance_quick_ball_switch'),
                      value: settings.quickBallEnabled,
                      onChanged: _setQuickBallEnabled,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                  ],
                ),
              ),
              _divider(colors),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  children: [
                    _gestureHint(
                      colors,
                      icon: Icons.touch_app_outlined,
                      title: 'Tap',
                      detail: 'Open Quick Add with the custom numeric keypad',
                    ),
                    const SizedBox(height: 10),
                    _gestureHint(
                      colors,
                      icon: Icons.donut_large_rounded,
                      title: 'Long-press',
                      detail:
                          'Fan out the radial menu for Expense, Income, '
                          'Transfer, Favourites and Receipt',
                    ),
                    const SizedBox(height: 10),
                    _gestureHint(
                      colors,
                      icon: Icons.open_with_rounded,
                      title: 'Drag',
                      detail: 'Move freely and snap to either edge',
                    ),
                  ],
                ),
              ),
              _divider(colors),
              InkWell(
                key: const Key('appearance_reset_quick_ball'),
                onTap: _resetQuickBallPosition,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      _iconBox(colors, Icons.restart_alt_rounded),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reset position',
                              style: AppFonts.ibmPlexSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: colors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              settings.quickBallSide == QuickBallSide.left
                                  ? 'Currently resting on the left edge'
                                  : 'Currently resting on the right edge',
                              style: AppFonts.ibmPlexSans(
                                fontSize: 12,
                                color: colors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Reset',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colors.brand,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(AppColors colors, String label) {
    return Padding(
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label,
        style: AppFonts.ibmPlexSans(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.8,
          color: colors.textSecondary,
        ),
      ),
    );
  }

  Widget _card(AppColors colors, {required List<Widget> children}) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: colors.outlineMuted),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  Widget _iconBox(AppColors colors, IconData icon, {bool emphasized = false}) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: emphasized
            ? colors.brandStrong
            : colors.brandContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(
        icon,
        size: 18,
        color: emphasized ? colors.onBrand : colors.brand,
      ),
    );
  }

  Widget _divider(AppColors colors) {
    return Divider(height: 1, indent: 66, color: colors.outlineMuted);
  }

  Widget _themeOption(
    AppColors colors, {
    required Key key,
    required IconData icon,
    required String title,
    required String subtitle,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: key,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              _iconBox(colors, icon, emphasized: selected),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Icon(
                selected
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 22,
                color: selected ? colors.brand : colors.textTertiary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gestureHint(
    AppColors colors, {
    required IconData icon,
    required String title,
    required String detail,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: colors.brand),
        const SizedBox(width: 10),
        Expanded(
          child: RichText(
            text: TextSpan(
              style: AppFonts.ibmPlexSans(
                fontSize: 12,
                height: 1.35,
                color: colors.textSecondary,
              ),
              children: [
                TextSpan(
                  text: '$title — ',
                  style: AppFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: colors.textPrimary,
                  ),
                ),
                TextSpan(text: detail),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ThemeLivePreview extends StatelessWidget {
  const _ThemeLivePreview({
    required this.colors,
    required this.motion,
    required this.quickBallEnabled,
    required this.quickBallSide,
  });

  final AppColors colors;
  final AppMotion motion;
  final bool quickBallEnabled;
  final QuickBallSide quickBallSide;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      key: const Key('appearance_theme_preview'),
      duration: motion.short,
      curve: AppMotion.standard,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow,
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Miniature hero balance card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: colors.heroGradient,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Preview',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: colors.onBrand.withValues(alpha: 0.78),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          r'$2,450.00',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: colors.onBrand,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.onBrand.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        'On track',
                        style: AppFonts.ibmPlexSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colors.onBrand,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Miniature rows
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: colors.background,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outlineMuted),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        color: colors.brandContainer.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.local_cafe_rounded,
                        size: 15,
                        color: colors.brand,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Morning Coffee',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: colors.textPrimary,
                            ),
                          ),
                          Text(
                            'Food & Dining',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 10,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      r'-$4.50',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: colors.danger,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (quickBallEnabled)
            Positioned(
              right: quickBallSide == QuickBallSide.right ? 6 : null,
              left: quickBallSide == QuickBallSide.left ? 6 : null,
              bottom: 6,
              child: Container(
                width: 26,
                height: 26,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: colors.heroGradient,
                  boxShadow: [
                    BoxShadow(
                      color: colors.heroStart.withValues(alpha: 0.4),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Icon(Icons.add_rounded, size: 15, color: colors.onBrand),
              ),
            ),
        ],
      ),
    );
  }
}
