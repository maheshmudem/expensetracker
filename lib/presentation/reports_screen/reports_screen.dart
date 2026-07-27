import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import './widgets/category_breakdown_widget.dart';
import './widgets/money_overview_widget.dart';
import './widgets/spent_summary_widget.dart';
import './widgets/total_assets_widget.dart';

// TODO: Replace with [Riverpod/Bloc] for production

class CategoryExpenseModel {
  final String name;
  final IconData icon;
  final Color color;
  final double spent;
  final double budget;

  const CategoryExpenseModel({
    required this.name,
    required this.icon,
    required this.color,
    required this.spent,
    required this.budget,
  });

  double get progress => (spent / budget).clamp(0.0, 1.0);

  factory CategoryExpenseModel.fromMap(Map<String, dynamic> map) {
    return CategoryExpenseModel(
      name: map['name'] as String,
      icon: _iconFromName(map['icon'] as String),
      color: Color(map['color'] as int),
      spent: (map['spent'] as num).toDouble(),
      budget: (map['budget'] as num).toDouble(),
    );
  }

  static IconData _iconFromName(String name) {
    switch (name) {
      case 'shopping_basket':
        return Icons.shopping_basket_rounded;
      case 'directions_car':
        return Icons.directions_car_rounded;
      case 'play_circle':
        return Icons.play_circle_rounded;
      case 'local_pharmacy':
        return Icons.local_pharmacy_rounded;
      case 'shopping_bag':
        return Icons.shopping_bag_rounded;
      case 'receipt_long':
        return Icons.receipt_long_rounded;
      case 'flight':
        return Icons.flight_rounded;
      default:
        return Icons.more_horiz_rounded;
    }
  }
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  // TODO: Replace with [Riverpod/Bloc] for production
  String _selectedMonth = 'Jul';
  late List<CategoryExpenseModel> _categories;

  final List<String> _months = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
  ];

  final List<Map<String, dynamic>> _categoryMaps = [
    {
      'name': 'Food & Groceries',
      'icon': 'shopping_basket',
      'color': 0xFFEF6C00,
      'spent': 312.48,
      'budget': 400.0,
    },
    {
      'name': 'Transport',
      'icon': 'directions_car',
      'color': 0xFF1565C0,
      'spent': 138.90,
      'budget': 150.0,
    },
    {
      'name': 'Entertainment',
      'icon': 'play_circle',
      'color': 0xFF00838F,
      'spent': 127.45,
      'budget': 100.0,
    },
    {
      'name': 'Health',
      'icon': 'local_pharmacy',
      'color': 0xFFAD1457,
      'spent': 89.22,
      'budget': 200.0,
    },
    {
      'name': 'Shopping',
      'icon': 'shopping_bag',
      'color': 0xFF6A1B9A,
      'spent': 198.60,
      'budget': 300.0,
    },
    {
      'name': 'Bills & Utilities',
      'icon': 'receipt_long',
      'color': 0xFF37474F,
      'spent': 245.00,
      'budget': 250.0,
    },
    {
      'name': 'Travel',
      'icon': 'flight',
      'color': 0xFF2E7D32,
      'spent': 0.0,
      'budget': 200.0,
    },
  ];

  @override
  void initState() {
    super.initState();
    _categories = _categoryMaps.map(CategoryExpenseModel.fromMap).toList();
  }

  bool get _isTablet => MediaQuery.of(context).size.width >= 600;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: _buildAppBar(theme),
      body: SafeArea(
        top: false,
        child: _isTablet ? _buildTabletLayout() : _buildPhoneLayout(),
      ),
    );
  }

  PreferredSizeWidget _buildAppBar(ThemeData theme) {
    return AppBar(
      backgroundColor: AppTheme.backgroundLight,
      elevation: 0,
      scrolledUnderElevation: 1,
      automaticallyImplyLeading: false,
      title: Text(
        'Analytics',
        style: GoogleFonts.ibmPlexSans(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface,
        ),
      ),
      actions: [
        // Month selector — skeleton extracted: calendar icon + month label
        InkWell(
          onTap: _showMonthPicker,
          borderRadius: BorderRadius.circular(10),
          child: Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppTheme.surfaceLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.outlineLight),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.calendar_month_outlined,
                  size: 16,
                  color: AppTheme.primary,
                ),
                const SizedBox(width: 6),
                Text(
                  _selectedMonth,
                  style: GoogleFonts.ibmPlexSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showMonthPicker() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => Container(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select Month',
              style: GoogleFonts.ibmPlexSans(
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: _months.map((m) {
                final isSelected = m == _selectedMonth;
                return InkWell(
                  onTap: () {
                    setState(() => _selectedMonth = m);
                    Navigator.pop(context);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppTheme.primary
                          : AppTheme.surfaceVariantLight,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      m,
                      style: GoogleFonts.ibmPlexSans(
                        fontWeight: FontWeight.w600,
                        color: isSelected
                            ? Colors.white
                            : const Color(0xFF555555),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildPhoneLayout() {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Skeleton extracted: SpentSummaryCard — full width, bar chart inside
          SpentSummaryWidget(selectedMonth: _selectedMonth),
          const SizedBox(height: 16),
          // Skeleton extracted: TotalAssetsRow — label+amount + segmented bar + legend
          TotalAssetsWidget(),
          const SizedBox(height: 16),
          // Skeleton extracted: MoneyOverviewGrid — 2-col uniform grid
          MoneyOverviewWidget(),
          const SizedBox(height: 24),
          Text(
            'By Category',
            style: GoogleFonts.ibmPlexSans(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 10),
          CategoryBreakdownWidget(categories: _categories),
        ],
      ),
    );
  }

  Widget _buildTabletLayout() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 6,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 100),
            child: Column(
              children: [
                SpentSummaryWidget(selectedMonth: _selectedMonth),
                const SizedBox(height: 16),
                MoneyOverviewWidget(),
              ],
            ),
          ),
        ),
        Expanded(
          flex: 4,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(8, 8, 16, 100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TotalAssetsWidget(),
                const SizedBox(height: 16),
                Text(
                  'By Category',
                  style: GoogleFonts.ibmPlexSans(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
                CategoryBreakdownWidget(categories: _categories),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
