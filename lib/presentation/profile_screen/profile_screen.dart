import 'package:expensetracker/core/error/failure.dart';
import 'package:expensetracker/core/money/money_formatter.dart';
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
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_theme.dart';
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
    final theme = Theme.of(context);
    final user = ref.watch(userProvider).value;
    final settings = ref.watch(settingsProvider).value ?? AppSettings.defaults;
    final money = ref.watch(moneyFormatterProvider);
    final month = ref.watch(currentMonthProvider);
    final stats = ref.watch(profileStatsProvider);
    final budgets = ref.watch(budgetStatusProvider(month));

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: CustomScrollView(
        slivers: [
          // ── Header / Hero ──────────────────────────────────────────────
          SliverAppBar(
            expandedHeight: 220,
            pinned: true,
            backgroundColor: AppTheme.primary,
            elevation: 0,
            flexibleSpace: FlexibleSpaceBar(
              background: _buildProfileHero(theme, user),
            ),
            actions: [
              IconButton(
                icon: const Icon(Icons.edit_outlined, color: Colors.white),
                onPressed: _showEditProfile,
                tooltip: 'Edit Profile',
              ),
            ],
          ),

          // ── Body ───────────────────────────────────────────────────────
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Spending Summary Card
                  _async(
                    stats,
                    (s) => _async(
                      budgets,
                      (b) => _buildSpendingSummaryCard(
                        theme,
                        money,
                        month,
                        s,
                        BudgetSummary(b),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Category Breakdown
                  _async(
                    budgets,
                    (b) => _buildCategoryBreakdown(theme, money, b),
                  ),
                  const SizedBox(height: 20),

                  // Stats Row
                  _async(
                    stats,
                    (s) => _async(
                      budgets,
                      (b) => _buildStatsRow(theme, money, s, BudgetSummary(b)),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Account Settings
                  _buildSectionLabel(theme, 'Account Settings'),
                  const SizedBox(height: 8),
                  _buildSettingsGroup(theme, [
                    _SettingItem(
                      icon: Icons.person_outline_rounded,
                      label: 'Personal Information',
                      onTap: _showEditProfile,
                    ),
                    _SettingItem(
                      icon: Icons.lock_outline_rounded,
                      label: 'Change Password',
                      onTap: () => _showSheet(const ChangePasswordSheet()),
                    ),
                    _SettingItem(
                      icon: Icons.credit_card_outlined,
                      label: 'Accounts',
                      subtitle: 'Cash, savings and investments',
                      onTap: () => context.push(AppRoutes.accountsScreen),
                    ),
                    _SettingItem(
                      icon: Icons.category_outlined,
                      label: 'Categories',
                      subtitle: 'Names, icons and colours',
                      onTap: () => context.push(AppRoutes.categoriesScreen),
                    ),
                    _SettingItem(
                      icon: Icons.backup_outlined,
                      label: 'Backup & Export',
                      subtitle: 'Encrypted backup, restore and CSV',
                      onTap: () => context.push(AppRoutes.backupScreen),
                    ),
                  ]),
                  const SizedBox(height: 16),

                  // Preferences
                  _buildSectionLabel(theme, 'Preferences'),
                  const SizedBox(height: 8),
                  _buildSettingsGroup(theme, [
                    _SettingItem(
                      icon: Icons.notifications_outlined,
                      label: 'Notifications',
                      trailing: Switch(
                        key: const Key('profile_notifications_switch'),
                        value: settings.notificationsEnabled,
                        onChanged: _setNotifications,
                        activeThumbColor: AppTheme.primary,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                    _SettingItem(
                      icon: Icons.fingerprint_rounded,
                      label: 'Biometric Login',
                      trailing: Switch(
                        key: const Key('profile_biometric_switch'),
                        value: settings.biometricEnabled,
                        onChanged: _setBiometric,
                        activeThumbColor: AppTheme.primary,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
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
                  const SizedBox(height: 16),

                  // Support
                  _buildSectionLabel(theme, 'Support'),
                  const SizedBox(height: 8),
                  _buildSettingsGroup(theme, [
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
                  const SizedBox(height: 16),

                  // Sign Out
                  _buildSignOutButton(theme),
                  const SizedBox(height: 8),

                  // Version
                  Center(
                    child: Text(
                      'ExpenseTracker v1.0.0',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 11,
                        color: theme.colorScheme.onSurfaceVariant.withValues(
                          alpha: 0.5,
                        ),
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
  Widget _async<T>(AsyncValue<T> value, Widget Function(T data) builder) {
    return value.when(
      data: builder,
      loading: () => _card(
        child: const Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppTheme.primary,
            ),
          ),
        ),
      ),
      error: (_, _) => _card(
        child: Text(
          'This section could not be loaded.',
          style: AppFonts.ibmPlexSans(
            fontSize: 12,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: child,
    );
  }

  // ── Hero ──────────────────────────────────────────────────────────────────
  Widget _buildProfileHero(ThemeData theme, UserProfile? user) {
    final memberSince = user == null
        ? ''
        : 'Member since ${DateFormat('MMMM yyyy').format(user.createdAt)}';
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppTheme.primary, Color(0xFF2E7D32), AppTheme.secondary],
          stops: [0.0, 0.55, 1.0],
        ),
      ),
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
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.2),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Container(
                        color: AppTheme.primaryContainer,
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
                            color: AppTheme.primary,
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
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(
                              Icons.email_outlined,
                              size: 13,
                              color: Colors.white70,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                user?.email ?? '',
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 12,
                                  color: Colors.white70,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 12,
                              color: Colors.white54,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              memberSince,
                              style: AppFonts.ibmPlexSans(
                                fontSize: 11,
                                color: Colors.white54,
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
    ThemeData theme,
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
        ? AppTheme.warning
        : AppTheme.primary;
    final saved = stats.savedMinor;
    final savedColor = saved >= 0 ? AppTheme.success : AppTheme.warning;

    return _card(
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
                  color: theme.colorScheme.onSurface,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.primaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  month.longLabel,
                  style: AppFonts.ibmPlexSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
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
                  child: Text(
                    money.format(spent),
                    key: const Key('profile_spent'),
                    style: AppFonts.ibmPlexSans(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface,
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
                      color: theme.colorScheme.onSurfaceVariant,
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
              child: LinearProgressIndicator(
                value: spendProgress,
                minHeight: 8,
                backgroundColor: AppTheme.outlineVariantLight,
                valueColor: AlwaysStoppedAnimation<Color>(progressColor),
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
                  color: theme.colorScheme.onSurfaceVariant,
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
    ThemeData theme,
    MoneyFormatter money,
    List<CategoryBudgetStatus> statuses,
  ) {
    final totalSpent = statuses.fold<int>(0, (sum, s) => sum + s.spentMinor);
    final top = statuses.where((s) => s.spentMinor > 0).toList()
      ..sort((a, b) => b.spentMinor.compareTo(a.spentMinor));

    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Top Spending Categories',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: theme.colorScheme.onSurface,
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
                  color: theme.colorScheme.onSurfaceVariant,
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
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 90,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: status.spentMinor / totalSpent,
                        minHeight: 6,
                        backgroundColor: AppTheme.outlineVariantLight,
                        valueColor: AlwaysStoppedAnimation<Color>(color),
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
                          color: theme.colorScheme.onSurface,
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
    ThemeData theme,
    MoneyFormatter money,
    ProfileStats stats,
    BudgetSummary summary,
  ) {
    final score = summary.score;
    return Row(
      children: [
        _buildStatCard(
          theme,
          icon: Icons.receipt_long_outlined,
          iconColor: AppTheme.catTransport,
          label: 'Transactions',
          value: '${stats.transactionCount}',
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          theme,
          icon: Icons.trending_down_rounded,
          iconColor: AppTheme.catFood,
          label: 'Avg / Day',
          value: money.formatWhole(stats.averagePerDayMinor),
        ),
        const SizedBox(width: 12),
        _buildStatCard(
          theme,
          icon: Icons.emoji_events_outlined,
          iconColor: AppTheme.success,
          label: 'Budget Score',
          value: score == null ? '—' : '$score%',
        ),
      ],
    );
  }

  Widget _buildStatCard(
    ThemeData theme, {
    required IconData icon,
    required Color iconColor,
    required String label,
    required String value,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Icon(icon, size: 22, color: iconColor),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                value,
                key: Key('profile_stat_$label'),
                style: AppFonts.ibmPlexSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              textAlign: TextAlign.center,
              style: AppFonts.ibmPlexSans(
                fontSize: 10,
                color: theme.colorScheme.onSurfaceVariant,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  // ── Settings Helpers ──────────────────────────────────────────────────────
  Widget _buildSectionLabel(ThemeData theme, String label) {
    return Text(
      label,
      style: AppFonts.ibmPlexSans(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
        color: theme.colorScheme.onSurfaceVariant,
      ),
    );
  }

  Widget _buildSettingsGroup(ThemeData theme, List<_SettingItem> items) {
    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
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
                  top: i == 0 ? const Radius.circular(16) : Radius.zero,
                  bottom: isLast ? const Radius.circular(16) : Radius.zero,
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
                          color: AppTheme.primaryContainer.withValues(
                            alpha: 0.4,
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          item.icon,
                          size: 18,
                          color: AppTheme.primary,
                        ),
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
                                color: theme.colorScheme.onSurface,
                              ),
                            ),
                            if (item.subtitle != null) ...[
                              const SizedBox(height: 1),
                              Text(
                                item.subtitle!,
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 11,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      item.trailing ??
                          (item.onTap != null
                              ? Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: theme.colorScheme.onSurfaceVariant,
                                )
                              : const SizedBox.shrink()),
                    ],
                  ),
                ),
              ),
              if (!isLast)
                const Divider(
                  height: 1,
                  thickness: 1,
                  indent: 66,
                  color: AppTheme.outlineVariantLight,
                ),
            ],
          );
        }),
      ),
    );
  }

  Widget _buildSignOutButton(ThemeData theme) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        key: const Key('sign_out_button'),
        onPressed: _confirmSignOut,
        icon: const Icon(Icons.logout_rounded, size: 18),
        label: const Text('Sign Out'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.error,
          side: const BorderSide(color: AppTheme.error, width: 1),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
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

  Future<void> _setNotifications(bool enabled) async {
    final result = await ref
        .read(settingsRepositoryProvider)
        .setNotificationsEnabled(enabled: enabled);
    _showFailure(result.failureOrNull);
  }

  Future<void> _setBiometric(bool enabled) async {
    final result = await setBiometricLock(ref, enabled: enabled);
    _showFailure(result.failureOrNull);
  }

  void _showSheet(Widget sheet) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => sheet,
    );
  }

  void _showEditProfile() => _showSheet(const EditProfileSheet());

  Future<void> _confirmSignOut() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Sign Out',
          style: AppFonts.ibmPlexSans(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Are you sure you want to sign out of your account?',
          style: AppFonts.ibmPlexSans(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              'Cancel',
              style: AppFonts.ibmPlexSans(color: AppTheme.primary),
            ),
          ),
          TextButton(
            key: const Key('confirm_sign_out'),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(
              'Sign Out',
              style: AppFonts.ibmPlexSans(
                color: AppTheme.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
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
  final Widget? trailing;

  const _SettingItem({
    required this.icon,
    required this.label,
    this.subtitle,
    this.onTap,
    this.trailing,
  });
}
