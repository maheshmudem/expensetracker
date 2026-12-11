import 'package:expensetracker/core/platform/haptics.dart';
import 'package:expensetracker/features/auth/application/auth_providers.dart';
import 'package:expensetracker/features/auth/domain/auth.dart';
import 'package:expensetracker/theme/app_colors.dart';
import 'package:expensetracker/theme/app_fonts.dart';
import 'package:expensetracker/theme/app_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Register (first launch) and sign in to the local account.
///
/// Navigation is not done here: a successful sign-in changes the auth state
/// and the router redirects to Home.
class LoginScreen extends ConsumerStatefulWidget {
  /// Creates the screen.
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _isLoading = false;
  bool _isRegisterMode = false;
  final _nameController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  bool _obscureConfirm = true;
  String? _errorText;

  late AnimationController _slideController;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();
    // With no account on this device yet, start on the Register tab.
    _isRegisterMode =
        ref.read(authControllerProvider).value == AuthStatus.noAccount;
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _slideAnimation =
        Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero).animate(
          CurvedAnimation(parent: _slideController, curve: AppMotion.standard),
        );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = AppMotion.of(context);
    _slideController.duration = motion.medium;
    if (!motion.enabled) {
      _slideController.value = 1;
    } else if (_slideController.status == AnimationStatus.dismissed) {
      _slideController.forward();
    }
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _nameController.dispose();
    _confirmPasswordController.dispose();
    _slideController.dispose();
    super.dispose();
  }

  void _toggleMode() {
    ref.read(hapticsProvider).selection();
    setState(() {
      _isRegisterMode = !_isRegisterMode;
      _errorText = null;
      _formKey.currentState?.reset();
    });
    if (AppMotion.of(context).enabled) {
      _slideController.reset();
      _slideController.forward();
    } else {
      _slideController.value = 1;
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _isLoading = true;
      _errorText = null;
    });
    final auth = ref.read(authControllerProvider.notifier);
    final result = _isRegisterMode
        ? await auth.register(
            name: _nameController.text,
            email: _emailController.text,
            password: _passwordController.text,
          )
        : await auth.signIn(
            email: _emailController.text,
            password: _passwordController.text,
          );
    if (!mounted) return;
    // On success the router leaves this screen by itself.
    setState(() {
      _isLoading = false;
      _errorText = result.failureOrNull?.message;
    });
  }

  void _showForgotPassword() {
    showDialog<void>(
      context: context,
      builder: (ctx) {
        final colors = ctx.colors;
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Text(
            'Forgot your password?',
            style: AppFonts.ibmPlexSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            'Your account and data exist only on this device, so the password '
            'cannot be reset by email. If you made a backup, reinstall the app '
            'and restore it with your backup passphrase. Otherwise the only way '
            'forward is to reinstall the app and start again.',
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              height: 1.5,
              color: colors.textSecondary,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(
                'OK',
                style: AppFonts.ibmPlexSans(
                  fontWeight: FontWeight.w600,
                  color: colors.brand,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final motion = AppMotion.of(context);
    return Scaffold(
      backgroundColor: colors.background,
      body: Stack(
        children: [
          // Top green gradient header
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 240,
              decoration: BoxDecoration(
                gradient: colors.heroGradient,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(36),
                  bottomRight: Radius.circular(36),
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: -40,
                    right: -30,
                    child: Container(
                      width: 160,
                      height: 160,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.onBrand.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -20,
                    left: -20,
                    child: Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: colors.onBrand.withValues(alpha: 0.06),
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: colors.onBrand,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              Icons.account_balance_wallet_rounded,
                              color: colors.heroStart,
                              size: 26,
                            ),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            _isRegisterMode ? 'Create Account' : 'Welcome Back',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 26,
                              fontWeight: FontWeight.w700,
                              color: colors.onBrand,
                              letterSpacing: -0.3,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _isRegisterMode
                                ? 'Start tracking your expenses today'
                                : 'Sign in to your ExpenseTracker account',
                            style: AppFonts.ibmPlexSans(
                              fontSize: 13,
                              color: colors.onBrand.withValues(alpha: 0.78),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Form card
          Positioned.fill(
            top: 200,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
              child: SlideTransition(
                position: _slideAnimation,
                child: Container(
                  decoration: BoxDecoration(
                    color: colors.surface,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: colors.outlineMuted),
                    boxShadow: [
                      BoxShadow(
                        color: colors.shadow,
                        blurRadius: 24,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(24),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Mode tabs
                        Container(
                          decoration: BoxDecoration(
                            color: colors.surfaceMuted,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          padding: const EdgeInsets.all(4),
                          child: Row(
                            children: [
                              _buildTab(
                                colors,
                                motion,
                                'Sign In',
                                !_isRegisterMode,
                              ),
                              _buildTab(
                                colors,
                                motion,
                                'Register',
                                _isRegisterMode,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        if (_isRegisterMode) ...[
                          _buildLabel(colors, 'Full Name'),
                          const SizedBox(height: 8),
                          _buildTextField(
                            colors,
                            controller: _nameController,
                            hint: 'John Doe',
                            icon: Icons.person_outline_rounded,
                            validator: AuthRules.validateName,
                          ),
                          const SizedBox(height: 16),
                        ],
                        _buildLabel(colors, 'Email Address'),
                        const SizedBox(height: 8),
                        _buildTextField(
                          colors,
                          controller: _emailController,
                          hint: 'you@example.com',
                          icon: Icons.email_outlined,
                          keyboardType: TextInputType.emailAddress,
                          validator: AuthRules.validateEmail,
                        ),
                        const SizedBox(height: 16),
                        _buildLabel(colors, 'Password'),
                        const SizedBox(height: 8),
                        _buildTextField(
                          colors,
                          controller: _passwordController,
                          hint: '••••••••',
                          icon: Icons.lock_outline_rounded,
                          obscure: _obscurePassword,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                              size: 20,
                              color: colors.textSecondary,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                          validator: (v) {
                            if (_isRegisterMode) {
                              return AuthRules.validateNewPassword(v);
                            }
                            return (v?.isEmpty ?? true)
                                ? 'Password is required'
                                : null;
                          },
                        ),
                        if (_isRegisterMode) ...[
                          const SizedBox(height: 16),
                          _buildLabel(colors, 'Confirm Password'),
                          const SizedBox(height: 8),
                          _buildTextField(
                            colors,
                            controller: _confirmPasswordController,
                            hint: '••••••••',
                            icon: Icons.lock_outline_rounded,
                            obscure: _obscureConfirm,
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscureConfirm
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 20,
                                color: colors.textSecondary,
                              ),
                              onPressed: () => setState(
                                () => _obscureConfirm = !_obscureConfirm,
                              ),
                            ),
                            validator: (v) {
                              if (v?.isEmpty ?? true) {
                                return 'Please confirm password';
                              }
                              if (v != _passwordController.text) {
                                return 'Passwords do not match';
                              }
                              return null;
                            },
                          ),
                        ],
                        if (!_isRegisterMode) ...[
                          const SizedBox(height: 12),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: _showForgotPassword,
                              style: TextButton.styleFrom(
                                padding: EdgeInsets.zero,
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: Text(
                                'Forgot Password?',
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: colors.brand,
                                ),
                              ),
                            ),
                          ),
                        ],
                        if (_errorText != null) ...[
                          const SizedBox(height: 16),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.dangerContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              _errorText!,
                              style: AppFonts.ibmPlexSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: colors.danger,
                              ),
                            ),
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _submit,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: colors.brandStrong,
                              foregroundColor: colors.onBrand,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _isLoading
                                ? SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: colors.onBrand,
                                    ),
                                  )
                                : Text(
                                    _isRegisterMode
                                        ? 'Create Account'
                                        : 'Sign In',
                                    style: AppFonts.ibmPlexSans(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Center(
                          child: GestureDetector(
                            onTap: _toggleMode,
                            child: RichText(
                              text: TextSpan(
                                text: _isRegisterMode
                                    ? 'Already have an account? '
                                    : "Don't have an account? ",
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 13,
                                  color: colors.textSecondary,
                                ),
                                children: [
                                  TextSpan(
                                    text: _isRegisterMode
                                        ? 'Sign In'
                                        : 'Register',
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
                        ),
                        const SizedBox(height: 16),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.lock_outline_rounded,
                              size: 14,
                              color: colors.textTertiary,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'Your data stays encrypted on this device',
                                textAlign: TextAlign.center,
                                style: AppFonts.ibmPlexSans(
                                  fontSize: 12,
                                  color: colors.textTertiary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTab(
    AppColors colors,
    AppMotion motion,
    String label,
    bool isActive,
  ) {
    return Expanded(
      child: GestureDetector(
        onTap: () {
          if (isActive) return;
          _toggleMode();
        },
        child: AnimatedContainer(
          duration: motion.short,
          curve: AppMotion.standard,
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isActive ? colors.surfaceRaised : Colors.transparent,
            borderRadius: BorderRadius.circular(9),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: colors.shadow.withValues(alpha: 0.12),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            style: AppFonts.ibmPlexSans(
              fontSize: 14,
              fontWeight: isActive ? FontWeight.w600 : FontWeight.w400,
              color: isActive ? colors.brand : colors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLabel(AppColors colors, String text) {
    return Text(
      text,
      style: AppFonts.ibmPlexSans(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: colors.textSecondary,
      ),
    );
  }

  Widget _buildTextField(
    AppColors colors, {
    required TextEditingController controller,
    required String hint,
    required IconData icon,
    bool obscure = false,
    Widget? suffixIcon,
    TextInputType? keyboardType,
    String? Function(String?)? validator,
  }) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      validator: validator,
      style: AppFonts.ibmPlexSans(fontSize: 14, color: colors.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        prefixIcon: Icon(icon, size: 20, color: colors.textSecondary),
        suffixIcon: suffixIcon,
        filled: true,
        fillColor: colors.surfaceMuted,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.brand, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.danger),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
    );
  }
}
