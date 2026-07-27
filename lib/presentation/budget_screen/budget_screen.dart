import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:sizer/sizer.dart';

import '../../theme/app_theme.dart';

// ─── Data Model ────────────────────────────────────────────────────────────────

class _BudgetCategory {
  final String name;
  final IconData icon;
  final Color color;
  double limit;
  final double spent;

  _BudgetCategory({
    required this.name,
    required this.icon,
    required this.color,
    required this.limit,
    required this.spent,
  });

  double get progress => limit > 0 ? (spent / limit).clamp(0.0, 1.0) : 0.0;
  double get remaining => (limit - spent).clamp(0.0, double.infinity);
  bool get isOverBudget => spent > limit && limit > 0;
  bool get isNearLimit => progress >= 0.85 && !isOverBudget;
}

// ─── Screen ────────────────────────────────────────────────────────────────────

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  final List<_BudgetCategory> _categories = [
    _BudgetCategory(
      name: 'Food & Dining',
      icon: Icons.restaurant_rounded,
      color: AppTheme.catFood,
      limit: 500,
      spent: 342,
    ),
    _BudgetCategory(
      name: 'Transport',
      icon: Icons.directions_car_rounded,
      color: AppTheme.catTransport,
      limit: 200,
      spent: 178,
    ),
    _BudgetCategory(
      name: 'Shopping',
      icon: Icons.shopping_bag_rounded,
      color: AppTheme.catShopping,
      limit: 300,
      spent: 415,
    ),
    _BudgetCategory(
      name: 'Health',
      icon: Icons.favorite_rounded,
      color: AppTheme.catHealth,
      limit: 150,
      spent: 62,
    ),
    _BudgetCategory(
      name: 'Entertainment',
      icon: Icons.movie_rounded,
      color: AppTheme.catEntertainment,
      limit: 100,
      spent: 88,
    ),
    _BudgetCategory(
      name: 'Bills & Utilities',
      icon: Icons.receipt_long_rounded,
      color: AppTheme.catBills,
      limit: 400,
      spent: 380,
    ),
    _BudgetCategory(
      name: 'Travel',
      icon: Icons.flight_rounded,
      color: AppTheme.catTravel,
      limit: 250,
      spent: 0,
    ),
    _BudgetCategory(
      name: 'Other',
      icon: Icons.more_horiz_rounded,
      color: AppTheme.catOther,
      limit: 100,
      spent: 45,
    ),
  ];

  double get _totalBudget => _categories.fold(0, (sum, c) => sum + c.limit);
  double get _totalSpent => _categories.fold(0, (sum, c) => sum + c.spent);
  double get _totalRemaining =>
      (_totalBudget - _totalSpent).clamp(0, double.infinity);
  double get _overallProgress =>
      _totalBudget > 0 ? (_totalSpent / _totalBudget).clamp(0.0, 1.0) : 0.0;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _fadeAnim = CurvedAnimation(parent: _animController, curve: Curves.easeOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _openEditDialog(_BudgetCategory category) {
    final controller = TextEditingController(
      text: category.limit.toStringAsFixed(0),
    );
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => _EditLimitSheet(
        category: category,
        controller: controller,
        onSave: (newLimit) {
          setState(() => category.limit = newLimit);
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final overBudgetCount = _categories.where((c) => c.isOverBudget).length;
    final nearLimitCount = _categories.where((c) => c.isNearLimit).length;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: FadeTransition(
        opacity: _fadeAnim,
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(),
          slivers: [
            // ── App Bar ──────────────────────────────────────────────────────
            SliverAppBar(
              expandedHeight: 0,
              floating: true,
              snap: true,
              backgroundColor: AppTheme.backgroundLight,
              elevation: 0,
              title: Text(
                'Budget Manager',
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF1A1A1A),
                ),
              ),
              actions: [
                IconButton(
                  onPressed: _showAddCategoryInfo,
                  icon: const Icon(
                    Icons.info_outline_rounded,
                    color: AppTheme.primary,
                  ),
                  tooltip: 'Budget tips',
                ),
              ],
            ),

            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 4.w),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(height: 1.h),

                    // ── Overview Card ─────────────────────────────────────────
                    _OverviewCard(
                      totalBudget: _totalBudget,
                      totalSpent: _totalSpent,
                      totalRemaining: _totalRemaining,
                      overallProgress: _overallProgress,
                      overBudgetCount: overBudgetCount,
                      nearLimitCount: nearLimitCount,
                    ),

                    SizedBox(height: 2.h),

                    // ── Alert Banner ──────────────────────────────────────────
                    if (overBudgetCount > 0)
                      _AlertBanner(
                        message:
                            '$overBudgetCount ${overBudgetCount == 1 ? 'category has' : 'categories have'} exceeded the budget limit.',
                        color: AppTheme.error,
                        icon: Icons.warning_amber_rounded,
                      ),
                    if (overBudgetCount > 0) SizedBox(height: 1.h),
                    if (nearLimitCount > 0 && overBudgetCount == 0)
                      _AlertBanner(
                        message:
                            '$nearLimitCount ${nearLimitCount == 1 ? 'category is' : 'categories are'} approaching the limit.',
                        color: AppTheme.warning,
                        icon: Icons.notifications_active_rounded,
                      ),
                    if (nearLimitCount > 0 && overBudgetCount == 0)
                      SizedBox(height: 1.h),

                    // ── Section Header ────────────────────────────────────────
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Category Limits',
                          style: GoogleFonts.ibmPlexSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF1A1A1A),
                          ),
                        ),
                        Text(
                          'Tap to edit',
                          style: GoogleFonts.ibmPlexSans(
                            fontSize: 12,
                            color: AppTheme.primary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    SizedBox(height: 1.5.h),
                  ],
                ),
              ),
            ),

            // ── Category Cards ────────────────────────────────────────────────
            SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: 4.w),
              sliver: SliverList(
                delegate: SliverChildBuilderDelegate((context, index) {
                  final cat = _categories[index];
                  return Padding(
                    padding: EdgeInsets.only(bottom: 1.5.h),
                    child: _CategoryBudgetCard(
                      category: cat,
                      onEdit: () => _openEditDialog(cat),
                    ),
                  );
                }, childCount: _categories.length),
              ),
            ),

            SliverToBoxAdapter(child: SizedBox(height: 3.h)),
          ],
        ),
      ),
    );
  }

  void _showAddCategoryInfo() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.lightbulb_rounded, color: AppTheme.primary),
            const SizedBox(width: 8),
            Text(
              'Budget Tips',
              style: GoogleFonts.ibmPlexSans(
                fontWeight: FontWeight.w700,
                fontSize: 16,
              ),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _tipRow('50/30/20 Rule', 'Needs 50%, Wants 30%, Savings 20%'),
            const SizedBox(height: 10),
            _tipRow(
              'Track Weekly',
              'Review spending every week to stay on track',
            ),
            const SizedBox(height: 10),
            _tipRow('Buffer Zone', 'Set limits 10–15% below your actual max'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Got it',
              style: GoogleFonts.ibmPlexSans(
                color: AppTheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tipRow(String title, String desc) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.check_circle_rounded,
          color: AppTheme.primary,
          size: 16,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: GoogleFonts.ibmPlexSans(
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
              Text(
                desc,
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 12,
                  color: const Color(0xFF777777),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ─── Overview Card ─────────────────────────────────────────────────────────────

class _OverviewCard extends StatelessWidget {
  final double totalBudget;
  final double totalSpent;
  final double totalRemaining;
  final double overallProgress;
  final int overBudgetCount;
  final int nearLimitCount;

  const _OverviewCard({
    required this.totalBudget,
    required this.totalSpent,
    required this.totalRemaining,
    required this.overallProgress,
    required this.overBudgetCount,
    required this.nearLimitCount,
  });

  @override
  Widget build(BuildContext context) {
    final progressColor = overallProgress >= 1.0
        ? AppTheme.error
        : overallProgress >= 0.85
        ? AppTheme.warning
        : AppTheme.primary;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(4.w),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [AppTheme.primary, Color(0xFF2E7D32)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(60),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Monthly Budget',
                style: GoogleFonts.ibmPlexSans(
                  color: Colors.white70,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(30),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  '${(overallProgress * 100).toStringAsFixed(0)}% used',
                  style: GoogleFonts.ibmPlexSans(
                    color: Colors.white,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: 0.8.h),
          Text(
            '\$${totalBudget.toStringAsFixed(0)}',
            style: GoogleFonts.ibmPlexSans(
              color: Colors.white,
              fontSize: 32,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          SizedBox(height: 1.5.h),

          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: overallProgress,
              backgroundColor: Colors.white.withAlpha(40),
              valueColor: AlwaysStoppedAnimation<Color>(
                overallProgress >= 1.0
                    ? Colors.redAccent
                    : overallProgress >= 0.85
                    ? Colors.orangeAccent
                    : Colors.white,
              ),
              minHeight: 8,
            ),
          ),
          SizedBox(height: 1.5.h),

          // Stats row
          Row(
            children: [
              Expanded(
                child: _statItem(
                  'Spent',
                  '\$${totalSpent.toStringAsFixed(0)}',
                  Colors.white70,
                ),
              ),
              Container(
                width: 1,
                height: 30,
                color: Colors.white.withAlpha(40),
              ),
              Expanded(
                child: _statItem(
                  'Remaining',
                  '\$${totalRemaining.toStringAsFixed(0)}',
                  Colors.white70,
                  center: true,
                ),
              ),
              Container(
                width: 1,
                height: 30,
                color: Colors.white.withAlpha(40),
              ),
              Expanded(
                child: _statItem(
                  'Categories',
                  '${8 - overBudgetCount} OK',
                  Colors.white70,
                  right: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statItem(
    String label,
    String value,
    Color labelColor, {
    bool center = false,
    bool right = false,
  }) {
    return Padding(
      padding: EdgeInsets.only(
        left: right
            ? 12
            : center
            ? 12
            : 0,
        right: right
            ? 0
            : center
            ? 12
            : 12,
      ),
      child: Column(
        crossAxisAlignment: right
            ? CrossAxisAlignment.end
            : center
            ? CrossAxisAlignment.center
            : CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: GoogleFonts.ibmPlexSans(
              color: labelColor,
              fontSize: 11,
              fontWeight: FontWeight.w400,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: GoogleFonts.ibmPlexSans(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Alert Banner ──────────────────────────────────────────────────────────────

class _AlertBanner extends StatelessWidget {
  final String message;
  final Color color;
  final IconData icon;

  const _AlertBanner({
    required this.message,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: color.withAlpha(20),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withAlpha(60)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.ibmPlexSans(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Category Budget Card ──────────────────────────────────────────────────────

class _CategoryBudgetCard extends StatelessWidget {
  final _BudgetCategory category;
  final VoidCallback onEdit;

  const _CategoryBudgetCard({required this.category, required this.onEdit});

  @override
  Widget build(BuildContext context) {
    final progressColor = category.isOverBudget
        ? AppTheme.error
        : category.isNearLimit
        ? AppTheme.warning
        : category.color;

    final statusLabel = category.isOverBudget
        ? 'Over budget'
        : category.isNearLimit
        ? 'Near limit'
        : category.limit == 0
        ? 'No limit set'
        : 'On track';

    final statusColor = category.isOverBudget
        ? AppTheme.error
        : category.isNearLimit
        ? AppTheme.warning
        : AppTheme.success;

    return GestureDetector(
      onTap: onEdit,
      child: Container(
        padding: EdgeInsets.all(3.5.w),
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: category.isOverBudget
                ? AppTheme.error.withAlpha(60)
                : AppTheme.outlineLight,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(8),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            // Header row
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: category.color.withAlpha(20),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(category.icon, color: category.color, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        style: GoogleFonts.ibmPlexSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1A1A1A),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            statusLabel,
                            style: GoogleFonts.ibmPlexSans(
                              fontSize: 11,
                              color: statusColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Text(
                          '\$${category.spent.toStringAsFixed(0)}',
                          style: GoogleFonts.ibmPlexSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: category.isOverBudget
                                ? AppTheme.error
                                : const Color(0xFF1A1A1A),
                          ),
                        ),
                        Text(
                          ' / \$${category.limit.toStringAsFixed(0)}',
                          style: GoogleFonts.ibmPlexSans(
                            fontSize: 12,
                            color: const Color(0xFF888888),
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      category.isOverBudget
                          ? '-\$${(category.spent - category.limit).toStringAsFixed(0)} over'
                          : '\$${category.remaining.toStringAsFixed(0)} left',
                      style: GoogleFonts.ibmPlexSans(
                        fontSize: 11,
                        color: category.isOverBudget
                            ? AppTheme.error
                            : const Color(0xFF777777),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 8),
                Icon(
                  Icons.edit_rounded,
                  size: 16,
                  color: AppTheme.primary.withAlpha(150),
                ),
              ],
            ),

            SizedBox(height: 1.2.h),

            // Progress bar
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: category.progress,
                    backgroundColor: progressColor.withAlpha(20),
                    valueColor: AlwaysStoppedAnimation<Color>(progressColor),
                    minHeight: 7,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '${(category.progress * 100).toStringAsFixed(0)}% of budget used',
                  style: GoogleFonts.ibmPlexSans(
                    fontSize: 10,
                    color: const Color(0xFFAAAAAA),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Edit Limit Bottom Sheet ───────────────────────────────────────────────────

class _EditLimitSheet extends StatefulWidget {
  final _BudgetCategory category;
  final TextEditingController controller;
  final void Function(double) onSave;

  const _EditLimitSheet({
    required this.category,
    required this.controller,
    required this.onSave,
  });

  @override
  State<_EditLimitSheet> createState() => _EditLimitSheetState();
}

class _EditLimitSheetState extends State<_EditLimitSheet> {
  String? _error;

  void _save() {
    final val = double.tryParse(widget.controller.text.trim());
    if (val == null || val < 0) {
      setState(() => _error = 'Enter a valid positive amount');
      return;
    }
    widget.onSave(val);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cat = widget.category;
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: const BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: EdgeInsets.fromLTRB(5.w, 2.h, 5.w, 3.h),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Handle
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppTheme.outlineLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            SizedBox(height: 2.h),

            // Category header
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: cat.color.withAlpha(20),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(cat.icon, color: cat.color, size: 22),
                ),
                const SizedBox(width: 12),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cat.name,
                      style: GoogleFonts.ibmPlexSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF1A1A1A),
                      ),
                    ),
                    Text(
                      'Current spend: \$${cat.spent.toStringAsFixed(0)}',
                      style: GoogleFonts.ibmPlexSans(
                        fontSize: 12,
                        color: const Color(0xFF777777),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            SizedBox(height: 2.5.h),

            Text(
              'Monthly Limit',
              style: GoogleFonts.ibmPlexSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF444444),
              ),
            ),
            SizedBox(height: 1.h),

            TextField(
              controller: widget.controller,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*')),
              ],
              autofocus: true,
              style: GoogleFonts.ibmPlexSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1A1A1A),
              ),
              decoration: InputDecoration(
                prefixText: '\$ ',
                prefixStyle: GoogleFonts.ibmPlexSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.primary,
                ),
                hintText: '0',
                errorText: _error,
                filled: true,
                fillColor: AppTheme.surfaceVariantLight,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(
                    color: AppTheme.primary,
                    width: 2,
                  ),
                ),
              ),
              onChanged: (_) => setState(() => _error = null),
            ),

            SizedBox(height: 1.h),

            // Quick amount chips
            Wrap(
              spacing: 8,
              children: [100, 200, 300, 500, 1000].map((amount) {
                return ActionChip(
                  label: Text('\$$amount'),
                  onPressed: () {
                    widget.controller.text = amount.toString();
                    setState(() => _error = null);
                  },
                  backgroundColor: AppTheme.surfaceVariantLight,
                  labelStyle: GoogleFonts.ibmPlexSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.primary,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                    side: const BorderSide(color: AppTheme.outlineLight),
                  ),
                );
              }).toList(),
            ),

            SizedBox(height: 2.h),

            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      side: const BorderSide(color: AppTheme.outlineLight),
                    ),
                    child: Text(
                      'Cancel',
                      style: GoogleFonts.ibmPlexSans(
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF555555),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  flex: 2,
                  child: ElevatedButton(
                    onPressed: _save,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      'Save Limit',
                      style: GoogleFonts.ibmPlexSans(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
