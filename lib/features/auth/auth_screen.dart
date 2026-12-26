import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/auth/auth_provider.dart';
import '../../core/l10n/app_strings.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/theme_provider.dart';
import '../../core/widgets/ambient_background.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/animated_interactions.dart';
import '../../core/widgets/backup_status_line.dart';
import '../../core/widgets/glass_surface.dart';
import '../../core/widgets/apple_logo.dart';
import '../../core/widgets/google_logo.dart';
import '../../core/widgets/inline_field_error.dart';
import '../../core/widgets/privacy_policy_link.dart';
import '../../data/remote/household_invite_service.dart';
import '../../data/remote/firestore_sync_service.dart';
import 'delete_account_flow.dart';

/// Screen 16: Required Sign in, Email verification & Account screen.
class AuthScreen extends ConsumerStatefulWidget {
  const AuthScreen({super.key});

  @override
  ConsumerState<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends ConsumerState<AuthScreen>
    with WidgetsBindingObserver {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final FocusNode _emailFocusNode = FocusNode();

  bool _showEmailForm = false;
  bool _showForgotPassword = false;
  bool _resetEmailSent = false;
  bool _isRegisterMode = true;
  bool _obscurePassword = true;
  int _resetEmailCooldown = 0;
  Timer? _resetEmailCooldownTimer;
  String? _activeSocialProvider;
  String? _emailError;
  String? _passwordError;
  String? _resentMessage;

  Timer? _verificationPollTimer;
  Timer? _resendCooldownTimer;
  int _resendCooldown = 0;

  static final RegExp _emailPattern = RegExp(
    r'^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$',
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _emailFocusNode.addListener(_handleEmailFocusChange);
  }

  @override
  void dispose() {
    _verificationPollTimer?.cancel();
    _resendCooldownTimer?.cancel();
    _resetEmailCooldownTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _emailFocusNode.removeListener(_handleEmailFocusChange);
    _emailFocusNode.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final pending = ref.read(authProvider).pendingVerificationEmail;
      if (pending != null) {
        ref.read(authProvider.notifier).checkEmailVerification();
      }
    }
  }

  void _syncVerificationPolling(String? pendingEmail) {
    if (pendingEmail != null) {
      _verificationPollTimer ??= Timer.periodic(const Duration(seconds: 3), (
        _,
      ) {
        if (!mounted) return;
        ref.read(authProvider.notifier).checkEmailVerification();
      });
    } else {
      _verificationPollTimer?.cancel();
      _verificationPollTimer = null;
      _resendCooldownTimer?.cancel();
      _resendCooldownTimer = null;
      _resendCooldown = 0;
      _resentMessage = null;
    }
  }

  void _startResendCooldown() {
    _resendCooldownTimer?.cancel();
    setState(() => _resendCooldown = 30);
    _resendCooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resendCooldown <= 1) {
        timer.cancel();
        setState(() => _resendCooldown = 0);
      } else {
        setState(() => _resendCooldown -= 1);
      }
    });
  }

  void _handleEmailFocusChange() {
    if (!_emailFocusNode.hasFocus && mounted) {
      final trimmed = _emailController.text.trim();
      if (trimmed.isNotEmpty && !_emailPattern.hasMatch(trimmed)) {
        setState(() {
          _emailError = ref.read(stringsProvider).enterValidEmailWarning;
        });
      }
    }
  }

  void _startResetEmailCooldown() {
    _resetEmailCooldownTimer?.cancel();
    setState(() => _resetEmailCooldown = 60);
    _resetEmailCooldownTimer = Timer.periodic(const Duration(seconds: 1), (
      timer,
    ) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_resetEmailCooldown <= 1) {
        timer.cancel();
        setState(() => _resetEmailCooldown = 0);
      } else {
        setState(() => _resetEmailCooldown -= 1);
      }
    });
  }

  Future<void> _submitPasswordReset() async {
    final s = ref.read(stringsProvider);
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      setState(() => _emailError = s.enterEmailWarning);
      return;
    }
    if (!_emailPattern.hasMatch(email)) {
      setState(() => _emailError = s.enterValidEmailWarning);
      return;
    }
    setState(() {
      _emailError = null;
      _resetEmailSent = false;
    });
    final ok = await ref
        .read(authProvider.notifier)
        .sendPasswordResetEmail(email: email);
    if (!mounted) return;
    if (ok) {
      setState(() => _resetEmailSent = true);
      _startResetEmailCooldown();
    }
  }

  Future<void> _resendPasswordResetEmail() async {
    if (_resetEmailCooldown > 0) return;
    await _submitPasswordReset();
  }

  Future<void> _submitEmailAuth() async {
    final s = ref.read(stringsProvider);
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    final String? emailError;
    if (email.isEmpty) {
      emailError = s.enterEmailWarning;
    } else if (!_emailPattern.hasMatch(email)) {
      emailError = s.enterValidEmailWarning;
    } else {
      emailError = null;
    }

    final passwordError = password.trim().length < 6
        ? s.enterPasswordWarning
        : null;

    if (emailError != null || passwordError != null) {
      setState(() {
        _emailError = emailError;
        _passwordError = passwordError;
      });
      return;
    }

    final notifier = ref.read(authProvider.notifier);
    if (_isRegisterMode) {
      await notifier.registerWithEmail(email: email, password: password);
    } else {
      await notifier.signInWithEmail(email: email, password: password);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = ref.watch(stringsProvider);
    final auth = ref.watch(authProvider);
    final onSurface = theme.colorScheme.onSurface;
    final subtextColor = theme.colorScheme.onSurfaceVariant;
    final user = auth.user;

    _syncVerificationPolling(auth.pendingVerificationEmail);

    if (!auth.isInitialized) {
      return const PopScope(
        canPop: false,
        child: Scaffold(
          body: AmbientBackground(
            child: SafeArea(child: TodayLoadingSkeleton()),
          ),
        ),
      );
    }

    final canPop =
        GoRouter.maybeOf(context)?.canPop() ?? Navigator.of(context).canPop();
    final allowBack = user != null && canPop;

    return PopScope(
      canPop: allowBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && user == null) {
          if (auth.pendingVerificationEmail != null) {
            ref.read(authProvider.notifier).cancelPendingVerification();
          } else if (_showForgotPassword) {
            setState(() {
              _showForgotPassword = false;
              _resetEmailSent = false;
              _emailError = null;
            });
          } else if (_showEmailForm) {
            setState(() {
              _showEmailForm = false;
              _emailError = null;
              _passwordError = null;
            });
          }
        }
      },
      child: Scaffold(
        body: AmbientBackground(
          child: SafeArea(
            child: user == null
                ? _buildCenteredLogin(
                    context: context,
                    theme: theme,
                    s: s,
                    auth: auth,
                    onSurface: onSurface,
                    subtextColor: subtextColor,
                  )
                : _buildAccountView(
                    context: context,
                    theme: theme,
                    s: s,
                    auth: auth,
                    user: user,
                    allowBack: allowBack,
                    onSurface: onSurface,
                    subtextColor: subtextColor,
                  ),
          ),
        ),
      ),
    );
  }

  Widget _buildCenteredLogin({
    required BuildContext context,
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
    required Color onSurface,
    required Color subtextColor,
  }) {
    final pendingEmail = auth.pendingVerificationEmail;

    return Stack(
      children: [
        LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: (constraints.maxHeight - 48).clamp(
                  0.0,
                  double.infinity,
                ),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: FadeSlideIn(
                    child: GlassSurface(
                      key: const ValueKey('auth_login_card'),
                      borderRadius: 28,
                      padding: const EdgeInsets.all(24),
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        switchOutCurve: Curves.easeInCubic,
                        child: pendingEmail != null
                            ? _buildPendingVerificationStep(
                                theme: theme,
                                s: s,
                                auth: auth,
                                email: pendingEmail,
                                onSurface: onSurface,
                                subtextColor: subtextColor,
                              )
                            : _showForgotPassword
                            ? _buildForgotPasswordStep(
                                theme: theme,
                                s: s,
                                auth: auth,
                                onSurface: onSurface,
                                subtextColor: subtextColor,
                              )
                            : _showEmailForm
                            ? _buildEmailFormStep(
                                theme: theme,
                                s: s,
                                auth: auth,
                                onSurface: onSurface,
                                subtextColor: subtextColor,
                              )
                            : Column(
                                key: const ValueKey('auth_choice_with_privacy'),
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  _buildChoiceStep(
                                    theme: theme,
                                    s: s,
                                    auth: auth,
                                    onSurface: onSurface,
                                    subtextColor: subtextColor,
                                  ),
                                  const SizedBox(height: 8),
                                  const PrivacyPolicyLink(),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 12,
          right: 20,
          child: _LoginLanguageSwitch(
            onLanguageChanged: () {
              if (_emailError != null ||
                  _passwordError != null ||
                  _resentMessage != null) {
                setState(() {
                  _emailError = null;
                  _passwordError = null;
                  _resentMessage = null;
                });
              }
            },
          ),
        ),
      ],
    );
  }

  Widget _buildChoiceStep({
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
    required Color onSurface,
    required Color subtextColor,
  }) {
    return Column(
      key: const ValueKey('auth_choice_step'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.peach.withValues(alpha: 0.25),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.8),
                width: 2,
              ),
            ),
            child: Icon(Icons.pets_rounded, size: 30, color: onSurface),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          s.signInPromptTitle,
          textAlign: TextAlign.center,
          style: AppTheme.headingStyle(fontSize: 24, color: onSurface),
        ),
        const SizedBox(height: 6),
        Text(
          s.signInBlurb,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: subtextColor),
        ),
        if (auth.errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.overdue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              auth.errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.overdue,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: 20),
        PressableScale(
          onTap: auth.isLoading
              ? null
              : () async {
                  setState(() => _activeSocialProvider = 'google');
                  try {
                    await ref.read(authProvider.notifier).signInWithGoogle();
                  } finally {
                    if (mounted) setState(() => _activeSocialProvider = null);
                  }
                },
          child: Container(
            height: 52,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                colors: [AppColors.ctaStart, AppColors.ctaEnd],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFC86E50).withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: auth.isLoading && _activeSocialProvider != 'apple'
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.ink,
                      ),
                    )
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const GoogleLogoBadge(size: 26),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            s.continueWithGoogle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTheme.headingStyle(
                              fontSize: 16,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
        if (isAppleSignInPlatform) ...[
          const SizedBox(height: 12),
          _buildAppleSignInButton(theme: theme, s: s, auth: auth),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: Divider(color: onSurface.withValues(alpha: 0.14))),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                s.orDivider,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: subtextColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Expanded(child: Divider(color: onSurface.withValues(alpha: 0.14))),
          ],
        ),
        const SizedBox(height: 14),
        PressableScale(
          onTap: auth.isLoading
              ? null
              : () => setState(() => _showEmailForm = true),
          child: GlassSurface(
            borderRadius: 26,
            child: SizedBox(
              height: 52,
              width: double.infinity,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Center(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.mail_outline_rounded,
                        size: 20,
                        color: onSurface,
                      ),
                      const SizedBox(width: 10),
                      Flexible(
                        child: Text(
                          s.useEmailToRegister,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppTheme.headingStyle(
                            fontSize: 15,
                            color: onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAppleSignInButton({
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final bgColor = isDark ? Colors.white : Colors.black;
    final fgColor = isDark ? Colors.black : Colors.white;
    final showSpinner = auth.isLoading && _activeSocialProvider == 'apple';

    return PressableScale(
      key: const ValueKey('apple_sign_in_button'),
      onTap: auth.isLoading
          ? null
          : () async {
              setState(() => _activeSocialProvider = 'apple');
              try {
                await ref.read(authProvider.notifier).signInWithApple();
              } finally {
                if (mounted) setState(() => _activeSocialProvider = null);
              }
            },
      child: Container(
        height: 52,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          color: bgColor,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.16 : 0.22),
              blurRadius: 14,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Center(
          child: showSpinner
              ? SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: fgColor,
                  ),
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppleLogoMark(size: 20, color: fgColor),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        s.continueWithApple,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.headingStyle(
                          fontSize: 16,
                          color: fgColor,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildEmailFormStep({
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
    required Color onSurface,
    required Color subtextColor,
  }) {
    return Column(
      key: const ValueKey('auth_email_step'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PressableScale(
              onTap: () => setState(() {
                _showEmailForm = false;
                _emailError = null;
                _passwordError = null;
              }),
              child: GlassSurface(
                borderRadius: 18,
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: Icon(Icons.chevron_left, size: 20, color: onSurface),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text(
                s.emailSignInTitle,
                textAlign: TextAlign.center,
                style: AppTheme.headingStyle(fontSize: 20, color: onSurface),
              ),
            ),
            const SizedBox(width: 36),
          ],
        ),
        const SizedBox(height: 14),
        GlassSegmentedControl<bool>(
          options: const [true, false],
          selected: _isRegisterMode,
          height: 42,
          labelBuilder: (isReg) => isReg ? s.registerTab : s.signInTab,
          onChanged: (isReg) => setState(() {
            _isRegisterMode = isReg;
            _emailError = null;
            _passwordError = null;
          }),
        ),
        if (auth.errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.overdue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              auth.errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.overdue,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        GlassSurface(
          borderRadius: 16,
          borderColor: _emailError != null ? AppColors.overdue : null,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: TextField(
            controller: _emailController,
            focusNode: _emailFocusNode,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            onChanged: (_) {
              if (_emailError != null) setState(() => _emailError = null);
            },
            decoration: InputDecoration(
              border: InputBorder.none,
              labelText: s.emailLabel,
              hintText: s.emailHint,
            ),
          ),
        ),
        InlineFieldError(message: _emailError),
        const SizedBox(height: 12),
        GlassSurface(
          borderRadius: 16,
          borderColor: _passwordError != null ? AppColors.overdue : null,
          padding: const EdgeInsets.only(left: 14, right: 6),
          child: TextField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            autofillHints: const [AutofillHints.password],
            onChanged: (_) {
              if (_passwordError != null) {
                setState(() => _passwordError = null);
              }
            },
            onSubmitted: (_) => auth.isLoading ? null : _submitEmailAuth(),
            decoration: InputDecoration(
              border: InputBorder.none,
              labelText: s.passwordLabel,
              hintText: s.passwordHint,
              suffixIcon: IconButton(
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                  size: 20,
                  color: subtextColor,
                ),
              ),
            ),
          ),
        ),
        InlineFieldError(message: _passwordError),
        if (!_isRegisterMode) ...[
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: auth.isLoading
                  ? null
                  : () => setState(() {
                      _showForgotPassword = true;
                      _resetEmailSent = false;
                      _emailError = null;
                    }),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.secondary,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
              child: Text(
                s.forgotPassword,
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        PressableScale(
          onTap: auth.isLoading ? null : _submitEmailAuth,
          child: Container(
            height: 52,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                colors: [AppColors.ctaStart, AppColors.ctaEnd],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFC86E50).withValues(alpha: 0.28),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Center(
              child: auth.isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.ink,
                      ),
                    )
                  : Text(
                      _isRegisterMode
                          ? s.createAccountButton
                          : s.signInWithEmail,
                      style: AppTheme.headingStyle(
                        fontSize: 17,
                        color: AppColors.ink,
                      ),
                    ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildForgotPasswordStep({
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
    required Color onSurface,
    required Color subtextColor,
  }) {
    return Column(
      key: const ValueKey('auth_forgot_password_step'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            PressableScale(
              onTap: () => setState(() {
                _showForgotPassword = false;
                _resetEmailSent = false;
                _emailError = null;
              }),
              child: GlassSurface(
                borderRadius: 18,
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Center(
                    child: Icon(Icons.chevron_left, size: 20, color: onSurface),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Text(
                s.resetPasswordTitle,
                textAlign: TextAlign.center,
                style: AppTheme.headingStyle(fontSize: 20, color: onSurface),
              ),
            ),
            const SizedBox(width: 36),
          ],
        ),
        const SizedBox(height: 22),
        Center(
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.peach.withValues(alpha: 0.25),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.8),
                width: 2,
              ),
            ),
            child: Icon(
              _resetEmailSent
                  ? Icons.mark_email_read_outlined
                  : Icons.lock_reset_rounded,
              size: 30,
              color: onSurface,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          _resetEmailSent ? s.resetEmailSentTitle : s.resetPasswordTitle,
          textAlign: TextAlign.center,
          style: AppTheme.headingStyle(fontSize: 23, color: onSurface),
        ),
        const SizedBox(height: 8),
        Text(
          _resetEmailSent ? s.resetEmailSentBody : s.resetPasswordSubtitle,
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: subtextColor,
            height: 1.45,
          ),
        ),
        if (!_resetEmailSent && auth.errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.overdue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              auth.errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.overdue,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        if (_resetEmailSent) ...[
          const SizedBox(height: 10),
          Text(
            _emailController.text.trim(),
            textAlign: TextAlign.center,
            style: theme.textTheme.titleSmall?.copyWith(
              color: onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            s.checkSpamFolder,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(color: subtextColor),
          ),
        ] else ...[
          const SizedBox(height: 22),
          GlassSurface(
            borderRadius: 16,
            borderColor: _emailError != null ? AppColors.overdue : null,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: TextField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.email],
              onChanged: (_) {
                if (_emailError != null) setState(() => _emailError = null);
              },
              onSubmitted: (_) =>
                  auth.isLoading ? null : _submitPasswordReset(),
              decoration: InputDecoration(
                border: InputBorder.none,
                labelText: s.emailLabel,
                hintText: s.emailHint,
              ),
            ),
          ),
          InlineFieldError(message: _emailError),
        ],
        const SizedBox(height: 22),
        PressableScale(
          onTap: auth.isLoading
              ? null
              : _resetEmailSent
              ? () => setState(() {
                  _showForgotPassword = false;
                  _resetEmailSent = false;
                  _isRegisterMode = false;
                })
              : _submitPasswordReset,
          child: Container(
            height: 52,
            width: double.infinity,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(26),
              gradient: const LinearGradient(
                colors: [AppColors.ctaStart, AppColors.ctaEnd],
              ),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFFC86E50).withValues(alpha: 0.24),
                  blurRadius: 14,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Center(
              child: auth.isLoading
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: AppColors.ink,
                      ),
                    )
                  : Text(
                      _resetEmailSent ? s.backToSignIn : s.sendResetLink,
                      style: AppTheme.headingStyle(
                        fontSize: 16,
                        color: AppColors.ink,
                      ),
                    ),
            ),
          ),
        ),
        if (_resetEmailSent) ...[
          const SizedBox(height: 10),
          TextButton(
            onPressed: auth.isLoading || _resetEmailCooldown > 0
                ? null
                : _resendPasswordResetEmail,
            child: Text(
              _resetEmailCooldown > 0
                  ? s.resendResetEmailIn(_resetEmailCooldown)
                  : s.resendResetEmail,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPendingVerificationStep({
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
    required String email,
    required Color onSurface,
    required Color subtextColor,
  }) {
    return Column(
      key: const ValueKey('auth_verify_step'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.peach.withValues(alpha: 0.25),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.8),
                width: 2,
              ),
            ),
            child: Icon(
              Icons.mark_email_unread_outlined,
              size: 30,
              color: onSurface,
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          s.verifyEmailTitle,
          textAlign: TextAlign.center,
          style: AppTheme.headingStyle(fontSize: 23, color: onSurface),
        ),
        const SizedBox(height: 8),
        Text(
          s.verifyEmailSubtitle(email),
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(color: subtextColor),
        ),
        if (auth.errorMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.overdue.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              auth.errorMessage!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.overdue,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ] else if (_resentMessage != null) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.secondary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              _resentMessage!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: AppColors.secondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.peach,
              ),
            ),
            const SizedBox(width: 10),
            Flexible(
              child: Text(
                s.waitingForVerification,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: subtextColor,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        PressableScale(
          onTap: (auth.isLoading || _resendCooldown > 0)
              ? null
              : () async {
                  final sent = await ref
                      .read(authProvider.notifier)
                      .resendVerificationEmail();
                  if (sent && mounted) {
                    setState(() => _resentMessage = s.verificationEmailResent);
                    _startResendCooldown();
                  }
                },
          child: GlassSurface(
            borderRadius: 24,
            child: SizedBox(
              height: 46,
              child: Center(
                child: Text(
                  _resendCooldown > 0
                      ? s.resendInSeconds(_resendCooldown)
                      : s.resendVerificationEmail,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: _resendCooldown > 0 ? subtextColor : onSurface,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        TextButton(
          onPressed: auth.isLoading
              ? null
              : () =>
                    ref.read(authProvider.notifier).cancelPendingVerification(),
          child: Text(s.useAnotherAccount),
        ),
      ],
    );
  }

  Widget _buildAccountView({
    required BuildContext context,
    required ThemeData theme,
    required AppStrings s,
    required AuthState auth,
    required AuthUser user,
    required bool allowBack,
    required Color onSurface,
    required Color subtextColor,
  }) {
    final providerBadge = switch (user.provider) {
      'email' => s.signedInWithEmail,
      'apple' => s.signedInWithApple,
      _ => s.signedInWithGoogle,
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            if (allowBack)
              PressableScale(
                onTap: () {
                  final router = GoRouter.maybeOf(context);
                  if (router != null && router.canPop()) {
                    router.pop();
                  } else if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  }
                },
                child: GlassSurface(
                  borderRadius: 22,
                  child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Center(
                      child: Icon(Icons.chevron_left, color: onSurface),
                    ),
                  ),
                ),
              )
            else
              const SizedBox(width: 44),
            Text(
              s.accountTitle,
              style: AppTheme.headingStyle(fontSize: 22, color: onSurface),
            ),
            const SizedBox(width: 44),
          ],
        ),
        const SizedBox(height: 22),
        FadeSlideIn(
          child: GlassSurface(
            borderRadius: 28,
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                _AccountAvatar(user: user, size: 64),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              user.displayName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: AppTheme.headingStyle(
                                fontSize: 22,
                                color: onSurface,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            tooltip: s.editDisplayName,
                            visualDensity: VisualDensity.compact,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            onPressed: auth.isLoading
                                ? null
                                : () =>
                                      _showEditDisplayNameDialog(context, user),
                            icon: Icon(
                              Icons.edit_outlined,
                              size: 18,
                              color: subtextColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        user.email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: subtextColor,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.secondary.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          providerBadge,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: AppColors.secondary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        if (user.provider == 'email') ...[
          FadeSlideIn(
            delay: const Duration(milliseconds: 50),
            child: GlassSurface(
              borderRadius: 24,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const GoogleLogoBadge(size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.connectGoogleForSyncTitle,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              s.connectGoogleForSyncSubtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (auth.errorMessage != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.overdue.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        auth.errorMessage!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.overdue,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),
                  PressableScale(
                    onTap: auth.isLoading
                        ? null
                        : () => ref
                              .read(authProvider.notifier)
                              .linkGoogleAccount(),
                    child: Container(
                      height: 48,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: const LinearGradient(
                          colors: [AppColors.ctaStart, AppColors.ctaEnd],
                        ),
                      ),
                      child: Center(
                        child: auth.isLoading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: AppColors.ink,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const GoogleLogoBadge(size: 24),
                                  const SizedBox(width: 8),
                                  Text(
                                    s.connectGoogleButton,
                                    style: AppTheme.headingStyle(
                                      fontSize: 15,
                                      color: AppColors.ink,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          FadeSlideIn(
            delay: const Duration(milliseconds: 75),
            child: GlassSurface(
              borderRadius: 24,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.cloud_done_outlined,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          s.cloudBackup,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  BackupStatusLine(s: s),
                  const SizedBox(height: 12),
                  _BackupCard(enabled: !auth.isLoading, userId: user.id),
                ],
              ),
            ),
          ),
        ] else
          FadeSlideIn(
            delay: const Duration(milliseconds: 50),
            child: GlassSurface(
              borderRadius: 24,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.cloud_done_outlined,
                        color: AppColors.secondary,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              s.syncReadyTitle,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: onSurface,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              s.syncReadySubtitle,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: subtextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  BackupStatusLine(s: s),
                  const SizedBox(height: 12),
                  _BackupCard(enabled: !auth.isLoading, userId: user.id),
                  if (user.provider == 'google') ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 44,
                      child: OutlinedButton.icon(
                        onPressed: auth.isLoading
                            ? null
                            : () => _confirmUnlinkGoogle(context, ref, s),
                        icon: const Icon(Icons.link_off_rounded, size: 18),
                        label: Text(s.unlinkGoogleAccount),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        const SizedBox(height: 18),
        FadeSlideIn(
          delay: const Duration(milliseconds: 100),
          child: PressableScale(
            onTap: auth.isLoading
                ? null
                : () => ref.read(authProvider.notifier).signOut(),
            child: GlassSurface(
              borderRadius: 24,
              padding: const EdgeInsets.symmetric(vertical: 15),
              child: Center(
                child: Text(
                  s.signOut,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.overdue,
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 24),
        const PrivacyPolicyLink(),
        const SizedBox(height: 4),
        Center(
          child: TextButton(
            onPressed: auth.isLoading
                ? null
                : () => confirmDeleteAccount(context, ref),
            style: TextButton.styleFrom(foregroundColor: AppColors.overdue),
            child: Text(s.deleteAccount),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmUnlinkGoogle(
    BuildContext context,
    WidgetRef ref,
    AppStrings s,
  ) async {
    // Push pending changes while still signed in; unlinking ends this session.
    unawaited(ref.read(firestoreSyncProvider).flushNow(force: true));
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: Text(s.unlinkGoogleConfirmTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(s.unlinkGoogleConfirmBody),
              const SizedBox(height: 14),
              BackupStatusLine(s: s),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(s.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.overdue,
                foregroundColor: Colors.white,
              ),
              child: Text(s.unlinkAction),
            ),
          ],
        );
      },
    );
    if (confirmed == true) {
      await ref.read(authProvider.notifier).unlinkGoogleAccount();
    }
  }

  Future<void> _showEditDisplayNameDialog(
    BuildContext context,
    AuthUser user,
  ) async {
    final s = ref.read(stringsProvider);
    final messenger = ScaffoldMessenger.of(context);
    final updatedName = await showDialog<String>(
      context: context,
      builder: (_) =>
          _EditDisplayNameDialog(s: s, initialName: user.displayName),
    );
    if (updatedName == null || !mounted) return;
    final trimmed = updatedName.trim();
    if (trimmed.isEmpty || trimmed == user.displayName) return;

    final ok = await ref.read(authProvider.notifier).updateDisplayName(trimmed);
    if (!ok || !mounted) return;
    await ref
        .read(householdShareControllerProvider.notifier)
        .updateCurrentUserDisplayName(trimmed);
    if (!mounted) return;
    messenger.showSnackBar(SnackBar(content: Text(s.displayNameSaved)));
  }
}

class _EditDisplayNameDialog extends StatefulWidget {
  const _EditDisplayNameDialog({required this.s, required this.initialName});

  final AppStrings s;
  final String initialName;

  @override
  State<_EditDisplayNameDialog> createState() => _EditDisplayNameDialogState();
}

class _EditDisplayNameDialogState extends State<_EditDisplayNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialName,
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _controller.text.trim();
    if (trimmed.isEmpty) {
      setState(() => _error = widget.s.enterDisplayNameWarning);
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    return AlertDialog(
      title: Text(s.editDisplayName),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: s.displayNameLabel,
          hintText: s.displayNameHint,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(s.cancel),
        ),
        FilledButton(onPressed: _submit, child: Text(s.save)),
      ],
    );
  }
}

class _BackupCard extends ConsumerStatefulWidget {
  const _BackupCard({required this.enabled, required this.userId});

  final bool enabled;
  final String userId;

  @override
  ConsumerState<_BackupCard> createState() => _BackupCardState();
}

class _BackupCardState extends ConsumerState<_BackupCard> {
  bool _busy = false;

  Future<void> _run() async {
    if (_busy || !widget.enabled) return;
    setState(() => _busy = true);
    await ref.read(firestoreSyncProvider).backupNow();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(stringsProvider);
    return SizedBox(
      height: 44,
      child: OutlinedButton.icon(
        onPressed: (_busy || !widget.enabled) ? null : _run,
        icon: _busy
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.cloud_upload_outlined, size: 18),
        label: Text(_busy ? s.backupButtonRunning : s.backupNowButton),
      ),
    );
  }
}

class _LoginLanguageSwitch extends ConsumerWidget {
  const _LoginLanguageSwitch({required this.onLanguageChanged});

  final VoidCallback onLanguageChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(languageProvider);
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;

    return GlassSurface(
      borderRadius: 20,
      padding: const EdgeInsets.all(4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (lang, shortLabel) in const [
            (AppLanguage.en, 'EN'),
            (AppLanguage.th, 'ไทย'),
          ])
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                if (current != lang) {
                  ref.read(languageProvider.notifier).setLanguage(lang);
                  onLanguageChanged();
                }
              },
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: current == lang ? AppColors.peach : Colors.transparent,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  shortLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: current == lang ? AppColors.ink : onSurface,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _AccountAvatar extends StatelessWidget {
  const _AccountAvatar({required this.user, required this.size});

  final AuthUser user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.peach,
      ),
      alignment: Alignment.center,
      child: Text(
        user.initial,
        style: AppTheme.headingStyle(
          fontSize: size * 0.42,
          color: AppColors.ink,
        ),
      ),
    );

    final url = user.photoUrl?.trim();
    if (url == null || url.isEmpty) return fallback;

    return ClipOval(
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => fallback,
      ),
    );
  }
}
