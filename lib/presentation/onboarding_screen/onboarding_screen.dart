import 'package:flutter/material.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/features/settings/application/settings_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../theme/app_theme.dart';

class _OnboardingPage {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final List<Color> gradientColors;

  const _OnboardingPage({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.gradientColors,
  });
}

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen>
    with TickerProviderStateMixin {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  late AnimationController _iconController;
  late Animation<double> _iconBounce;

  static const List<_OnboardingPage> _pages = [
    _OnboardingPage(
      title: 'Track Every\nExpense Easily',
      subtitle:
          'Log your daily spending in seconds. Categorize transactions and stay on top of where your money goes.',
      icon: Icons.receipt_long_rounded,
      iconBg: Color(0xFFE8F5E9),
      iconColor: AppTheme.primary,
      gradientColors: [Color(0xFFF0FAF0), Color(0xFFFFFFFF)],
    ),
    _OnboardingPage(
      title: 'Set Budgets,\nHit Your Goals',
      subtitle:
          'Create monthly budgets per category. Get smart alerts before you overspend and stay financially disciplined.',
      icon: Icons.savings_rounded,
      iconBg: Color(0xFFE0F2F1),
      iconColor: AppTheme.secondary,
      gradientColors: [Color(0xFFEEFBFA), Color(0xFFFFFFFF)],
    ),
    _OnboardingPage(
      title: 'Insights That\nActually Help',
      subtitle:
          'Visual reports and spending trends give you a clear picture of your financial health every month.',
      icon: Icons.insights_rounded,
      iconBg: Color(0xFFF3E5F5),
      iconColor: Color(0xFF7B1FA2),
      gradientColors: [Color(0xFFF9F0FF), Color(0xFFFFFFFF)],
    ),
  ];

  @override
  void initState() {
    super.initState();
    _iconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _iconBounce = Tween<double>(begin: 0.8, end: 1.0).animate(
      CurvedAnimation(parent: _iconController, curve: Curves.elasticOut),
    );
    _iconController.forward();
  }

  @override
  void dispose() {
    _pageController.dispose();
    _iconController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOutCubic,
      );
    } else {
      _finish();
    }
  }

  void _skip() => _finish();

  /// Remembers that onboarding is done; the router then shows Login.
  void _finish() {
    ref.read(settingsRepositoryProvider).setOnboardingSeen();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Column(
          children: [
            // Skip button
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Page indicator dots
                  Row(
                    children: List.generate(_pages.length, (i) {
                      final isActive = i == _currentPage;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 300),
                        margin: const EdgeInsets.only(right: 6),
                        width: isActive ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isActive
                              ? AppTheme.primary
                              : AppTheme.outlineLight,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  TextButton(
                    onPressed: _skip,
                    child: Text(
                      'Skip',
                      style: AppFonts.ibmPlexSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF888888),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            // Page content
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                onPageChanged: (index) {
                  setState(() => _currentPage = index);
                  _iconController.reset();
                  _iconController.forward();
                },
                itemCount: _pages.length,
                itemBuilder: (context, index) {
                  final p = _pages[index];
                  return _buildPage(p);
                },
              ),
            ),
            // Bottom CTA
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: ElevatedButton(
                      onPressed: _nextPage,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.primary,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _currentPage == _pages.length - 1
                                ? 'Get Started'
                                : 'Continue',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.arrow_forward_rounded, size: 18),
                        ],
                      ),
                    ),
                  ),
                  if (_currentPage == _pages.length - 1) ...[
                    const SizedBox(height: 14),
                    GestureDetector(
                      onTap: () => _finish(),
                      child: RichText(
                        text: TextSpan(
                          text: 'Already have an account? ',
                          style: AppFonts.ibmPlexSans(
                            fontSize: 13,
                            color: const Color(0xFF888888),
                          ),
                          children: [
                            TextSpan(
                              text: 'Sign In',
                              style: AppFonts.ibmPlexSans(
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
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPage(_OnboardingPage page) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 28),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Illustration area
          AnimatedBuilder(
            animation: _iconController,
            builder: (context, child) {
              return Transform.scale(scale: _iconBounce.value, child: child);
            },
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                color: page.iconBg,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(page.icon, size: 80, color: page.iconColor),
              ),
            ),
          ),
          const SizedBox(height: 48),
          Text(
            page.title,
            textAlign: TextAlign.center,
            style: AppFonts.ibmPlexSans(
              fontSize: 28,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A1A1A),
              height: 1.2,
              letterSpacing: -0.3,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            page.subtitle,
            textAlign: TextAlign.center,
            style: AppFonts.ibmPlexSans(
              fontSize: 15,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF666666),
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
