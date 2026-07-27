import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../routes/app_routes.dart';
import '../../theme/app_theme.dart';
import './widgets/action_buttons_widget.dart';
import './widgets/balance_display_widget.dart';
import './widgets/budget_progress_widget.dart';
import './widgets/home_chart_widget.dart';
import 'widgets/transection_item_widget.dart';

// TODO: Replace with [Riverpod/Bloc] for production

class TransactionModel {
  final String id;
  final String merchant;
  final String category;
  final String categoryIcon;
  final double amount;
  final bool isCredit;
  final DateTime date;
  final String? subAmount;
  final Color iconColor;

  const TransactionModel({
    required this.id,
    required this.merchant,
    required this.category,
    required this.categoryIcon,
    required this.amount,
    required this.isCredit,
    required this.date,
    this.subAmount,
    required this.iconColor,
  });

  factory TransactionModel.fromMap(Map<String, dynamic> map) {
    return TransactionModel(
      id: map['id'] as String,
      merchant: map['merchant'] as String,
      category: map['category'] as String,
      categoryIcon: map['categoryIcon'] as String,
      amount: (map['amount'] as num).toDouble(),
      isCredit: map['isCredit'] as bool,
      date: DateTime.parse(map['date'] as String),
      subAmount: map['subAmount'] as String?,
      iconColor: Color(map['iconColor'] as int),
    );
  }
}

class BudgetModel {
  final String id;
  final String category;
  final String icon;
  final double budgetAmount;
  final double spentAmount;
  final Color color;

  const BudgetModel({
    required this.id,
    required this.category,
    required this.icon,
    required this.budgetAmount,
    required this.spentAmount,
    required this.color,
  });

  double get progress => (spentAmount / budgetAmount).clamp(0.0, 1.0);
  double get remaining => budgetAmount - spentAmount;
  bool get isOverBudget => spentAmount > budgetAmount;
  bool get isAtRisk => progress > 0.8 && !isOverBudget;

  factory BudgetModel.fromMap(Map<String, dynamic> map) {
    return BudgetModel(
      id: map['id'] as String,
      category: map['category'] as String,
      icon: map['icon'] as String,
      budgetAmount: (map['budgetAmount'] as num).toDouble(),
      spentAmount: (map['spentAmount'] as num).toDouble(),
      color: Color(map['color'] as int),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  // TODO: Replace with [Riverpod/Bloc] for production
  late List<TransactionModel> _transactions;
  late List<BudgetModel> _budgets;
  late AnimationController _listAnimController;

  final List<Map<String, dynamic>> _transactionMaps = [
    {
      'id': 't1',
      'merchant': 'Whole Foods Market',
      'category': 'Food & Groceries',
      'categoryIcon': 'shopping_basket',
      'amount': 73.42,
      'isCredit': false,
      'date': '2026-07-26T11:20:00',
      'subAmount': null,
      'iconColor': 0xFFEF6C00,
    },
    {
      'id': 't2',
      'merchant': 'Uber',
      'category': 'Transport',
      'categoryIcon': 'directions_car',
      'amount': 18.75,
      'isCredit': false,
      'date': '2026-07-26T09:05:00',
      'subAmount': null,
      'iconColor': 0xFF1565C0,
    },
    {
      'id': 't3',
      'merchant': 'Netflix',
      'category': 'Entertainment',
      'categoryIcon': 'play_circle',
      'amount': 15.99,
      'isCredit': false,
      'date': '2026-07-25T18:30:00',
      'subAmount': null,
      'iconColor': 0xFF00838F,
    },
    {
      'id': 't4',
      'merchant': 'Salary Deposit',
      'category': 'Income',
      'categoryIcon': 'account_balance',
      'amount': 3200.00,
      'isCredit': true,
      'date': '2026-07-25T09:00:00',
      'subAmount': null,
      'iconColor': 0xFF2E7D32,
    },
    {
      'id': 't5',
      'merchant': 'CVS Pharmacy',
      'category': 'Health',
      'categoryIcon': 'local_pharmacy',
      'amount': 34.18,
      'isCredit': false,
      'date': '2026-07-24T16:45:00',
      'subAmount': null,
      'iconColor': 0xFFAD1457,
    },
    {
      'id': 't6',
      'merchant': 'Starbucks',
      'category': 'Food & Drinks',
      'categoryIcon': 'local_cafe',
      'amount': 6.85,
      'isCredit': false,
      'date': '2026-07-24T08:15:00',
      'subAmount': null,
      'iconColor': 0xFFEF6C00,
    },
  ];

  final List<Map<String, dynamic>> _budgetMaps = [
    {
      'id': 'b1',
      'category': 'Food & Groceries',
      'icon': 'shopping_basket',
      'budgetAmount': 400.0,
      'spentAmount': 312.48,
      'color': 0xFFEF6C00,
    },
    {
      'id': 'b2',
      'category': 'Transport',
      'icon': 'directions_car',
      'budgetAmount': 150.0,
      'spentAmount': 138.90,
      'color': 0xFF1565C0,
    },
    {
      'id': 'b3',
      'category': 'Entertainment',
      'icon': 'play_circle',
      'budgetAmount': 100.0,
      'spentAmount': 127.45,
      'color': 0xFF00838F,
    },
    {
      'id': 'b4',
      'category': 'Health',
      'icon': 'local_pharmacy',
      'budgetAmount': 200.0,
      'spentAmount': 89.22,
      'color': 0xFFAD1457,
    },
    {
      'id': 'b5',
      'category': 'Shopping',
      'icon': 'shopping_bag',
      'budgetAmount': 300.0,
      'spentAmount': 198.60,
      'color': 0xFF6A1B9A,
    },
  ];

  @override
  void initState() {
    super.initState();
    _transactions = _transactionMaps.map(TransactionModel.fromMap).toList();
    _budgets = _budgetMaps.map(BudgetModel.fromMap).toList();
    _listAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    Future.microtask(() => _listAnimController.forward());
  }

  @override
  void dispose() {
    _listAnimController.dispose();
    super.dispose();
  }

  bool get _isTablet => MediaQuery.of(context).size.width >= 600;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: _isTablet ? _buildTabletLayout(theme) : _buildPhoneLayout(theme),
      ),
    );
  }

  Widget _buildPhoneLayout(ThemeData theme) {
    return CustomScrollView(
      physics: const BouncingScrollPhysics(),
      slivers: [
        _buildSliverAppBar(theme),
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HomeChartWidget(transactions: _transactions),
              BalanceDisplayWidget(
                totalBalance: 6631.34,
                changePercent: 1.74,
                changeAmount: 87.90,
              ),
              const SizedBox(height: 20),
              ActionButtonsWidget(
                onAdd: () => context.go(AppRoutes.addExpenseScreen),
                onReports: () => context.go(AppRoutes.reportsScreen),
              ),
              const SizedBox(height: 24),
              _buildSectionHeader(
                theme,
                'Recent Transactions',
                onSeeAll: () {},
              ),
              const SizedBox(height: 8),
              _buildTransactionList(theme),
              const SizedBox(height: 24),
              _buildSectionHeader(theme, 'Monthly Budgets', onSeeAll: () {}),
              const SizedBox(height: 8),
              BudgetProgressWidget(budgets: _budgets),
              const SizedBox(height: 100),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTabletLayout(ThemeData theme) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 6,
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              _buildSliverAppBar(theme),
              SliverToBoxAdapter(
                child: Column(
                  children: [
                    HomeChartWidget(transactions: _transactions),
                    BalanceDisplayWidget(
                      totalBalance: 6631.34,
                      changePercent: 1.74,
                      changeAmount: 87.90,
                    ),
                    const SizedBox(height: 20),
                    ActionButtonsWidget(
                      onAdd: () => context.go(AppRoutes.addExpenseScreen),
                      onReports: () => context.go(AppRoutes.reportsScreen),
                    ),
                    const SizedBox(height: 24),
                    _buildSectionHeader(
                      theme,
                      'Recent Transactions',
                      onSeeAll: () {},
                    ),
                    const SizedBox(height: 8),
                    _buildTransactionList(theme),
                    const SizedBox(height: 100),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(width: 1, color: AppTheme.outlineLight),
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 16),
                _buildSectionHeader(theme, 'Monthly Budgets', onSeeAll: () {}),
                const SizedBox(height: 8),
                BudgetProgressWidget(budgets: _budgets),
                const SizedBox(height: 100),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSliverAppBar(ThemeData theme) {
    return SliverAppBar(
      backgroundColor: AppTheme.backgroundLight,
      elevation: 0,
      floating: true,
      snap: true,
      pinned: false,
      toolbarHeight: 60,
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.primary,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              'ET',
              style: GoogleFonts.ibmPlexSans(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Text(
            'ExpenseTracker',
            style: GoogleFonts.ibmPlexSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search_rounded),
          onPressed: () {},
          color: theme.colorScheme.onSurface,
        ),
        IconButton(
          icon: const Icon(Icons.notifications_outlined),
          onPressed: () {},
          color: theme.colorScheme.onSurface,
        ),
        const SizedBox(width: 4),
      ],
    );
  }

  Widget _buildSectionHeader(
    ThemeData theme,
    String title, {
    VoidCallback? onSeeAll,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: theme.colorScheme.onSurface,
            ),
          ),
          if (onSeeAll != null)
            TextButton(
              onPressed: onSeeAll,
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                'See all',
                style: GoogleFonts.ibmPlexSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.primary,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTransactionList(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.surfaceLight,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(13),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: List.generate(_transactions.length, (index) {
            final delay = (index * 60).clamp(0, 400);
            final animation = CurvedAnimation(
              parent: _listAnimController,
              curve: Interval(
                delay / 600,
                (delay + 300) / 600,
                curve: Curves.easeOutCubic,
              ),
            );
            return AnimatedBuilder(
              animation: animation,
              builder: (_, child) => FadeTransition(
                opacity: animation,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, 0.3),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
              ),
              child: Column(
                children: [
                  TransactionItemWidget(transaction: _transactions[index]),
                  if (index < _transactions.length - 1)
                    Divider(
                      height: 1,
                      indent: 68,
                      endIndent: 16,
                      color: AppTheme.outlineVariantLight,
                    ),
                ],
              ),
            );
          }),
        ),
      ),
    );
  }
}
