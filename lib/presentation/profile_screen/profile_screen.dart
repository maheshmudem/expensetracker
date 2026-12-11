import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/core/providers.dart';
import 'package:expensetracker/core/time/local_date.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/features/budgets/application/budget_providers.dart';
import 'package:expensetracker/features/budgets/domain/budget.dart';
import 'package:expensetracker/features/reports/application/report_providers.dart';
import 'package:expensetracker/features/reports/domain/reports.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:expensetracker/features/settings/domain/app_settings.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/profile_sheets.dart';
import 'package:expensetracker/presentation/profile_screen/widgets/sheet_frame.dart';
import 'package:expensetracker/routes/app_routes.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:expensetracker/widget/animated_money.dart';
import 'package:expensetracker/widget/app_navigation.dart';
import 'package:expensetracker/widget/staggered_entrance.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

/// Profile tab: who is signed in, this month's figures and all settings.
class ProfileScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    final user = ref.watch(userProvider).value;
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final money = ref.watch(moneyFormatterProvider);
    final month = ref.watch(currentMonthProvider);
    final stats = ref.watch(profileStatsProvider);
    final budgets = ref.watch(budgetStatusProvider(month));
    final bottomPad = AppNavigation.bottomClearance(context) + 16;

    final themeSubtitle = switch (settings.themeMode) {
      AppThemeMode.system => 'System theme',
      AppThemeMode.light => 'Light theme',
      AppThemeMode.dark => 'Dark theme',
    };

    return Scaffold(
      backgroundColor: colors.background,
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // ── Header / Hero ──────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: colors.heroStart,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: _buildProfileHero(colors, user),
            ),
            actions: [
              IconButton(
                icon: Icon(Icons.edit_outlined, color: colors.onBrand),
                onPressed: _showEditProfile,
                tooltip: 'Edit Profile',
              ),
            ],
          ),

          // ── Body ───────────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.fromLTRB(16, 20, 16, bottomPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Spending Summary Card
                  StaggeredItem(
                    index: 0,
                    child: _async(
                      colors,
                      stats,
                      (s) => _async(
                        colors,
                        budgets,
                        (b) => _buildSpendingSummaryCard(
                          colors,
                          motion,
                          money,
                          month,
                          s,
                          BudgetSummary(b),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Category Breakdown
                  StaggeredItem(
                    index: 1,
                    child: _async(
                      colors,
                      budgets,
                      (b) => _buildCategoryBreakdown(colors, motion, money, b),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Stats Row
                  StaggeredItem(
                    index: 2,
                    child: _async(
                      colors,
                      stats,
                      (s) => _async(
                        colors,
                        budgets,
                        (b) =>
                            _buildStatsRow(colors, money, s, BudgetSummary(b)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Account
                  StaggeredItem(
                    index: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionLabel(colors, 'Account'),
                        const SizedBox(height: 8),
                        _buildSettingsGroup(colors, [
                          _SettingItem(
                            icon: Icons.person_outline_rounded,
                            label: 'Personal Information',
                            onTap: _showEditProfile,
                          ),
                          _SettingItem(
                            icon: Icons.lock_outline_rounded,
                            label: 'Change Password',
                            onTap: () =>
                                _showSheet(const ChangePasswordSheet()),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Money
                  StaggeredItem(
                    index: 4,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionLabel(colors, 'Money'),
                        const SizedBox(height: 8),
                        _buildSettingsGroup(colors, [
                          _SettingItem(
                            icon: Icons.account_balance_wallet_outlined,
                            label: 'Accounts',
                            subtitle: 'Cash, savings and investments',
                            onTap: () => context.push(AppRoutes.accountsScreen),
                          ),
                          _SettingItem(
                            icon: Icons.category_outlined,
                            label: 'Categories',
                            subtitle: 'Names, icons and colours',
                            onTap: () =>
                                context.push(AppRoutes.categoriesScreen),
                          ),
                          _SettingItem(
                            icon: Icons.label_outline_rounded,
                            label: 'Tags',
                            subtitle: 'Organise transactions with tags',
                            onTap: () => context.push(AppRoutes.tagsScreen),
                          ),
                          _SettingItem(
                            icon: Icons.star_outline_rounded,
                            label: 'Favourites',
                            subtitle: 'One-tap transaction templates',
                            onTap: () =>
                                context.push(AppRoutes.templatesScreen),
                          ),
                          _SettingItem(
                            icon: Icons.repeat_rounded,
                            label: 'Recurring & Subscriptions',
                            subtitle: 'Bills, salary and repeating entries',
                            onTap: () =>
                                context.push(AppRoutes.recurringScreen),
                          ),
                          _SettingItem(
                            icon: Icons.flag_outlined,
                            label: 'Savings Goals',
                            subtitle: 'Track targets and milestones',
                            onTap: () => context.push(AppRoutes.goalsScreen),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Settings
                  StaggeredItem(
                    index: 5,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionLabel(colors, 'Settings'),
                        const SizedBox(height: 8),
                        _buildSettingsGroup(colors, [
                          _SettingItem(
                            icon: Icons.shield_outlined,
                            label: 'Security',
                            subtitle: settings.appLockEnabled
                                ? 'App lock enabled'
                                : 'PIN, biometrics & privacy',
                            onTap: () =>
                                context.push(AppRoutes.securitySettingsScreen),
                          ),
                          _SettingItem(
                            icon: Icons.palette_outlined,
                            label: 'Appearance',
                            subtitle: themeSubtitle,
                            onTap: () => context.push(
                              AppRoutes.appearanceSettingsScreen,
                            ),
                          ),
                          _SettingItem(
                            icon: Icons.notifications_outlined,
                            label: 'Notifications',
                            subtitle: settings.notificationsEnabled
                                ? 'Reminders enabled'
                                : 'Reminders off',
                            onTap: () => context.push(
                              AppRoutes.notificationSettingsScreen,
                            ),
                          ),
                          _SettingItem(
                            icon: Icons.currency_exchange_rounded,
                            label: 'Currency & Region',
                            subtitle:
                                '${settings.currency.code} · '
                                '${settings.currency.name}',
                            onTap: () => _showSheet(const CurrencySheet()),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Data
                  StaggeredItem(
                    index: 6,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionLabel(colors, 'Data'),
                        const SizedBox(height: 8),
                        _buildSettingsGroup(colors, [
                          _SettingItem(
                            icon: Icons.backup_outlined,
                            label: 'Backup & Export',
                            subtitle: 'Encrypted backup, restore and CSV',
                            onTap: () => context.push(AppRoutes.backupScreen),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // About
                  StaggeredItem(
                    index: 7,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _buildSectionLabel(colors, 'About'),
                        const SizedBox(height: 8),
                        _buildSettingsGroup(colors, [
                          _SettingItem(
                            icon: Icons.help_outline_rounded,
                            label: 'Help & FAQ',
                            onTap: () => _showSheet(
                              const InfoSheet(
                                title: 'Help & FAQ',
                                sections: InfoSheet.help,
                              ),
                            ),
                          ),
                          _SettingItem(
                            icon: Icons.privacy_tip_outlined,
                            label: 'Privacy Policy',
                            onTap: () => _showSheet(
                              const InfoSheet(
                                title: 'Privacy Policy',
                                sections: InfoSheet.privacy,
                              ),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Sign Out
                  _buildSignOutButton(colors),
                  const SizedBox(height: 12),

                  // Version
                  Center(
                    child: Text(
                      'ExpenseTracker v1.0.0',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 11,
                        color: colors.textTertiary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Async helper ──────────────────────────────────────────────────────────
  Widget _async<T>(
    AppColors colors,
    AsyncValue<T> value,
    Widget Function(T data) builder,
  ) {
    return value.when(
      data: builder,
      loading: () => _card(
        colors,
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: colors.brand,
            ),
          ),
        ),
      ),
      error: (_, _) => _card(
        colors,
        child: Text(
          'This section could not be loaded.',
          style: AppFonts.ibmPlexSans(
            fontSize: 12,
            color: colors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _card(AppColors colors, {required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: child,
    );
  }

  // ── Hero ──────────────────────────────────────────────────────────────────
  Widget _buildProfileHero(AppColors colors, UserProfile? user) {
    final memberSince = user == null
        ? ''
        : 'Member since ${DateFormat('MMMM yyyy').format(user.createdAt)}';
    return Container(
      decoration: BoxDecoration(gradient: colors.heroGradient),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Row(
                children: [
                  // Avatar
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.onBrand, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: colors.shadow,
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Container(
                        color: colors.brandContainer,
                        alignment: Alignment.center,
                        child: Text(
                          user?.initials ?? '',
                          key: const Key('profile_initials'),
                          semanticsLabel: user == null
                              ? null
                              : 'Initials of ${user.displayName}',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 26,
                            fontWeight: FontWeight.w700,
                            color: colors.brand,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user?.displayName ?? '',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: colors.onBrand,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              Icons.email_outlined,
                              size: 13,
                              color: colors.onBrand.withValues(alpha: 0.78),
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                user?.email ?? '',
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 12,
                                  color: colors.onBrand.withValues(alpha: 0.78),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Icon(
                              Icons.calendar_today_outlined,
                              size: 12,
                              color: colors.onBrand.withValues(alpha: 0.65),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              memberSince,
                              style: AppFonts.ibmPlexSans(
                                fontSize: 11,
                                color: colors.onBrand.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Spending Summary Card ─────────────────────────────────────────────────
  Widget _buildSpendingSummaryCard(
    AppColors colors,
    AppMotion motion,
    MoneyFormatter money,
    YearMonth month,
    ProfileStats stats,
    BudgetSummary summary,
  ) {
    final spent = stats.spentMinor;
    final budget = summary.totalLimitMinor;
    final hasBudget = budget > 0;
    final double spendProgress = hasBudget
        ? (spent / budget).clamp(0.0, 1.0)
        : 0.0;
    final percentUsed = hasBudget ? spent * 100 ~/ budget : 0;
    final Color progressColor = spendProgress > 0.85
        ? colors.warning
        : colors.brand;
    final saved = stats.savedMinor;
    final savedColor = saved >= 0 ? colors.success : colors.warning;

    return _card(
      colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Monthly Spending',
                style: AppFonts.ibmPlexSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: colors.textPrimary,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.brandContainer.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  month.longLabel,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: colors.brand,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.bottomLeft,
                  child: AnimatedMoney(
                    minor: spent,
                    formatter: money,
                    textKey: const Key('profile_spent'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      letterSpacing: -0.5,
                    ),
                  ),
                ),
              ),
              if (hasBudget) ...[
                const SizedBox(width: 6),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    'of ${money.formatWhole(budget)}',
                    style: AppFonts.ibmPlexSans(
                      fontSize: 13,
                      color: colors.textSecondary,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          if (hasBudget) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: TweenAnimationBuilder<double>(
                tween: Tween<double>(begin: 0, end: spendProgress),
                duration: motion.long,
                curve: AppMotion.standard,
                builder: (_, value, _) => LinearProgressIndicator(
                  value: value,
                  minHeight: 8,
                  backgroundColor: colors.outlineMuted,
                  valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                hasBudget
                    ? '$percentUsed% of budget used'
                    : 'No monthly budget set',
                style: AppFonts.ibmPlexSans(
                  fontSize: 11,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.savings_outlined, size: 13, color: savedColor),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        saved >= 0
                            ? '${money.format(saved)} saved'
                            : '${money.format(-saved)} over income',
                        key: const Key('profile_saved'),
                        overflow: TextOverflow.ellipsis,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: savedColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ── Category Breakdown ────────────────────────────────────────────────────
  Widget _buildCategoryBreakdown(
    AppColors colors,
    AppMotion motion,
    MoneyFormatter money,
    List<CategoryBudgetStatus> statuses,
  ) {
    final totalSpent = statuses.fold<int>(0, (sum, s) => sum + s.spentMinor);
    final top = statuses.where((s) => s.spentMinor > 0).toList()
      ..sort((a, b) => b.spentMinor.compareTo(a.spentMinor));

    return _card(
      colors,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top Spending Categories',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: colors.textPrimary,
            ),
          ),
          const SizedBox(height: 14),
          if (top.isEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                'No spending yet this month',
                style: AppFonts.ibmPlexSans(
                  fontSize: 12,
                  color: colors.textSecondary,
                ),
              ),
            ),
          ...top.take(4).map((status) {
            final color = status.category.color;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      status.category.name,
                      overflow: TextOverflow.ellipsis,
                      style: AppFonts.ibmPlexSans(
                        fontSize: 12,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(
                          begin: 0,
                          end: status.spentMinor / totalSpent,
                        ),
                        duration: motion.long,
                        curve: AppMotion.standard,
                        builder: (_, value, _) => LinearProgressIndicator(
                          value: value,
                          minHeight: 6,
                          backgroundColor: colors.outlineMuted,
                          valueColor: AlwaysStoppedAnimation<Color>(color),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 52,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        money.formatWhole(status.spentMinor),
                        textAlign: TextAlign.right,
                        style: AppFonts.ibmPlexSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: colors.textPrimary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  // ── Stats Row ─────────────────────────────────────────────────────────────
  Widget _buildStatsRow(
    AppColors colors,
    MoneyFormatter money,
    ProfileStats stats,
    BudgetSummary summary,
  ) {
    final score = summary.score;
    return Row(
      children: [
        _buildStatCard(
          colors,
          icon: Icons.receipt_long_outlined,
          iconColor: colors.info,
          label: 'Transactions',
          value: Text(
            '${stats.transactionCount}',
            key: const Key('profile_stat_Transactions'),
            style: AppFonts.ibmPlexSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          colors,
          icon: Icons.trending_down_rounded,
          iconColor: colors.warning,
          label: 'Avg / Day',
          value: AnimatedMoney(
            minor: stats.averagePerDayMinor,
            formatter: money,
            format: (f, m) => f.formatWhole(m),
            textKey: const Key('profile_stat_Avg / Day'),
            style: AppFonts.ibmPlexSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          colors,
          icon: Icons.emoji_events_outlined,
          iconColor: colors.success,
          label: 'Budget Score',
          value: Text(
            score == null ? '—' : '$score%',
            key: const Key('profile_stat_Budget Score'),
            style: AppFonts.ibmPlexSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(
    AppColors colors, {
    required IconData icon,
    required Color iconColor,
    required String label,
    required Widget value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: colors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: colors.outlineMuted),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: 0.08),
              blurRadius: 12,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, size: 22, color: iconColor),
            const SizedBox(height: 6),
            FittedBox(fit: BoxFit.scaleDown, child: value),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppFonts.ibmPlexSans(
                fontSize: 10,
                color: colors.textSecondary,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── Settings Helpers ──────────────────────────────────────────────────────
  Widget _buildSectionLabel(AppColors colors, String label) {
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

  Widget _buildSettingsGroup(AppColors colors, List<_SettingItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineMuted),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: 0.08),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: List.generate(items.length, (i) {
          final item = items[i];
          final isLast = i == items.length - 1;
          return Column(
            children: [
              InkWell(
                onTap: item.onTap,
                borderRadius: BorderRadius.vertical(
                  top: i == 0 ? const Radius.circular(20) : Radius.zero,
                  bottom: isLast ? const Radius.circular(20) : Radius.zero,
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: colors.brandContainer.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(item.icon, size: 18, color: colors.brand),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.label,
                              style: AppFonts.ibmPlexSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: colors.textPrimary,
                              ),
                            ),
                            if (item.subtitle != null) ...[
                              const SizedBox(height: 1),
                              Text(
                                item.subtitle!,
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 11,
                                  color: colors.textSecondary,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (item.onTap != null)
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 18,
                          color: colors.textTertiary,
                        ),
                    ],
                  ),
                ),
              ),
              if (!isLast)
                Divider(
                  height: 1,
                  thickness: 1,
                  indent: 66,
                  color: colors.outlineMuted,
                ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildSignOutButton(AppColors colors) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        key: const Key('sign_out_button'),
        onPressed: _confirmSignOut,
        icon: const Icon(Icons.logout_rounded, size: 18),
        label: const Text('Sign Out'),
        style: OutlinedButton.styleFrom(
          foregroundColor: colors.danger,
          side: BorderSide(color: colors.danger, width: 1),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: AppFonts.ibmPlexSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  // ── Actions ───────────────────────────────────────────────────────────────
  void _showFailure(Failure? failure) {
    if (failure == null || !mounted) return;
    showSnack(ScaffoldMessenger.of(context), failure.message);
  }

  void _showSheet(Widget sheet) {
    showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );
  }

  void _showEditProfile() => _showSheet(const EditProfileSheet());

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Sign Out',
            style: AppFonts.ibmPlexSans(
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            'Are you sure you want to sign out of your account?',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(
                'Cancel',
                style: AppFonts.ibmPlexSans(color: colors.brand),
              ),
            ),
            TextButton(
              key: const Key('confirm_sign_out'),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                'Sign Out',
                style: AppFonts.ibmPlexSans(
                  color: colors.danger,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    ref.read(hapticsProvider).warning();
    // The router reacts to the new auth state; no navigation here.
    final result = await ref.read(authControllerProvider.notifier).signOut();
    _showFailure(result.failureOrNull);
  }
}

// ── Setting Item Model ────────────────────────────────────────────────────────
class _SettingItem {
  final IconData icon;
  final String label;
  final String? subtitle;
  final VoidCallback? onTap;

  const _SettingItem({
    required this.icon,
    required this.label,
    this.subtitle,
    this.onTap,
  });
}
