import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_router.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/role_shells.dart';
import '../application/session_controller.dart';
import '../data/auth_repository.dart';
import '../data/models/user_model.dart';

/// Responsive Login screen:
/// - Desktop (>= 840px): Split layout with hero gradient brand panel + form card.
/// - Mobile (< 840px): Curved hero gradient header flowing into the form card.
/// - Debug builds only: quick-fill chips for the four seed accounts.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _isSubmitting = false;
  String? _errorBanner;
  String? _identifierFieldError;
  String? _passwordFieldError;

  static const List<({String label, String identifier, String password})>
      _seedAccounts = [
    (label: 'Admin', identifier: 'admin@raahai.org', password: 'Admin@123'),
    (
      label: 'Reception',
      identifier: 'reception@raahai.org',
      password: 'Reception@123',
    ),
    (
      label: 'Volunteer',
      identifier: 'tariq.vol@raahai.org',
      password: 'Volunteer@123',
    ),
    (label: 'Applicant', identifier: '+923001112233', password: 'User@123'),
  ];

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _applySeedAccount(String identifier, String password) {
    setState(() {
      _identifierController.text = identifier;
      _passwordController.text = password;
      _errorBanner = null;
      _identifierFieldError = null;
      _passwordFieldError = null;
    });
  }

  ShellRole _shellRoleFor(UserRole role) {
    switch (role) {
      case UserRole.applicant:
        return ShellRole.applicant;
      case UserRole.volunteer:
        return ShellRole.volunteer;
      case UserRole.reception:
        return ShellRole.reception;
      case UserRole.admin:
        return ShellRole.admin;
    }
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _errorBanner = null;
      _identifierFieldError = null;
      _passwordFieldError = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    ref.read(sessionControllerProvider.notifier).clearNotice();
    setState(() => _isSubmitting = true);

    try {
      final authRepo = ref.read(authRepositoryProvider);
      final response = await authRepo.login(
        identifier: _identifierController.text.trim(),
        password: _passwordController.text,
      );

      if (!response.user.isActive) {
        if (mounted) {
          setState(() {
            _isSubmitting = false;
            _errorBanner =
                'Your account has been deactivated. Please contact your NGO administrator.';
          });
        }
        return;
      }

      await ref.read(sessionControllerProvider.notifier).setSignedIn(
            user: response.user,
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
          );
      ref.read(shellRoleProvider.notifier).state =
          _shellRoleFor(response.user.role);

      if (mounted) {
        context.go(AppRoutes.homeForRole(response.user.role));
      }
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _identifierFieldError = e.fieldError('identifier');
        _passwordFieldError = e.fieldError('password');
        _errorBanner = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorBanner = 'Unable to sign in right now. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionNotice = ref.watch(
      sessionControllerProvider.select((s) => s.noticeMessage),
    );
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 840;

    return Scaffold(
      body: isDesktop
          ? _DesktopSplitLayout(
              brandPanel: const _BrandPanel(isCompact: false),
              formPanel: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(32),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: _buildFormCard(context, sessionNotice),
                  ),
                ),
              ),
            )
          : _MobileCurvedLayout(
              brandHeader: const _BrandPanel(isCompact: true),
              formCard: _buildFormCard(context, sessionNotice),
            ),
    );
  }

  Widget _buildFormCard(BuildContext context, String? sessionNotice) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final bannerText = _errorBanner ?? sessionNotice;

    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: appTheme.borderColor),
        boxShadow: appTheme.cardShadow,
      ),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Welcome back',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Sign in with your email address or phone number.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.textTheme.bodySmall?.color,
              ),
            ),
            if (bannerText != null && bannerText.isNotEmpty) ...[
              const SizedBox(height: 16),
              _ErrorBanner(message: bannerText),
            ],
            const SizedBox(height: 20),
            AppTextField(
              controller: _identifierController,
              label: 'Email or phone number',
              hintText: 'e.g. +923001112233 or name@raahai.org',
              prefixIcon: Icons.person_outline_rounded,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              enabled: !_isSubmitting,
              errorText: _identifierFieldError,
              validator: (val) {
                final trimmed = val?.trim() ?? '';
                if (trimmed.isEmpty) {
                  return 'Please enter your email or phone number.';
                }
                if (trimmed.length < 3) {
                  return 'Must be at least 3 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            AppTextField(
              controller: _passwordController,
              label: 'Password',
              hintText: 'Enter your password',
              prefixIcon: Icons.lock_outline_rounded,
              isPassword: true,
              textInputAction: TextInputAction.done,
              enabled: !_isSubmitting,
              errorText: _passwordFieldError,
              onSubmitted: (_) => _submit(),
              validator: (val) {
                if (val == null || val.isEmpty) {
                  return 'Please enter your password.';
                }
                return null;
              },
            ),
            const SizedBox(height: 24),
            AppButton(
              label: 'Sign in',
              isLoading: _isSubmitting,
              onPressed: _isSubmitting ? null : _submit,
            ),
            const SizedBox(height: 16),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Need help?',
                  style: theme.textTheme.bodySmall,
                ),
                TextButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => context.go(AppRoutes.register),
                  child: const Text('Create applicant account'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            OutlinedButton.icon(
              icon: const Icon(Icons.volunteer_activism_outlined, size: 18),
              label: const Text('Apply for aid without login'),
              onPressed: _isSubmitting
                  ? null
                  : () => context.go(AppRoutes.publicApply),
            ),
            if (kDebugMode) ...[
              const Divider(height: 24),
              Text(
                'Quick-fill (debug only)',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.textTheme.bodySmall?.color,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: _seedAccounts.map((acc) {
                  return ActionChip(
                    avatar: const Icon(Icons.bolt_rounded, size: 16),
                    label: Text(acc.label),
                    onPressed: _isSubmitting
                        ? null
                        : () => _applySeedAccount(acc.identifier, acc.password),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DesktopSplitLayout extends StatelessWidget {
  const _DesktopSplitLayout({
    required this.brandPanel,
    required this.formPanel,
  });

  final Widget brandPanel;
  final Widget formPanel;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(flex: 5, child: brandPanel),
        Expanded(flex: 6, child: formPanel),
      ],
    );
  }
}

class _MobileCurvedLayout extends StatelessWidget {
  const _MobileCurvedLayout({
    required this.brandHeader,
    required this.formCard,
  });

  final Widget brandHeader;
  final Widget formCard;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return SingleChildScrollView(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          brandHeader,
          Transform.translate(
            offset: const Offset(0, -28),
            child: Container(
              decoration: BoxDecoration(
                color: theme.scaffoldBackgroundColor,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(28),
                ),
              ),
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              child: formCard,
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.isCompact});

  final bool isCompact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      decoration: BoxDecoration(gradient: appTheme.heroGradient),
      padding: EdgeInsets.fromLTRB(
        isCompact ? 24 : 48,
        isCompact ? 48 : 48,
        isCompact ? 24 : 48,
        isCompact ? 52 : 48,
      ),
      child: SafeArea(
        bottom: false,
        child: Column(
          mainAxisAlignment:
              isCompact ? MainAxisAlignment.start : MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: isCompact ? 52 : 64,
              height: isCompact ? 52 : 64,
              decoration: BoxDecoration(
                color: Colors.white.withOpacity(0.16),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.white.withOpacity(0.28),
                ),
              ),
              child: Icon(
                Icons.volunteer_activism_rounded,
                color: Colors.white,
                size: isCompact ? 28 : 34,
              ),
            ),
            SizedBox(height: isCompact ? 16 : 28),
            Text(
              'RaahAI',
              style: (isCompact
                      ? theme.textTheme.headlineMedium
                      : theme.textTheme.displaySmall)
                  ?.copyWith(
                color: Colors.white,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Insight → Validate → Prioritize → Act → Deliver',
              style: theme.textTheme.titleSmall?.copyWith(
                color: Colors.white.withOpacity(0.92),
                fontWeight: FontWeight.w600,
              ),
            ),
            if (!isCompact) ...[
              const SizedBox(height: 16),
              Text(
                'Autonomous humanitarian case intelligence connecting citizens in need, reception teams, and field volunteers.',
                style: theme.textTheme.bodyLarge?.copyWith(
                  color: Colors.white.withOpacity(0.84),
                  height: 1.5,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final danger = appTheme.statusObjectionRaised;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: danger.withOpacity(0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: danger.withOpacity(0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.error_outline_rounded, size: 20, color: danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: danger,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
