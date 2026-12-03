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

/// Self-registration screen for Applicants only.
/// Clearly informs users that Volunteer and Staff accounts are created by the NGO.
class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  final _cityController = TextEditingController();

  bool _isSubmitting = false;
  String? _errorBanner;
  String? _contactError;
  String? _nameFieldError;
  String? _emailFieldError;
  String? _phoneFieldError;
  String? _passwordFieldError;
  String? _cityFieldError;

  @override
  void dispose() {
    _fullNameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _passwordController.dispose();
    _cityController.dispose();
    super.dispose();
  }

  _PasswordStrength _evaluateStrength(String password) {
    if (password.isEmpty) {
      return const _PasswordStrength(score: 0, label: 'Enter a password');
    }
    var points = 0;
    if (password.length >= 6) points++;
    if (password.length >= 10) points++;
    if (RegExp(r'[A-Z]').hasMatch(password) &&
        RegExp(r'[a-z]').hasMatch(password)) {
      points++;
    }
    if (RegExp(r'[0-9]').hasMatch(password)) points++;
    if (RegExp(r'[^A-Za-z0-9]').hasMatch(password)) points++;

    if (password.length < 6 || points <= 1) {
      return const _PasswordStrength(score: 0.25, label: 'Weak');
    }
    if (points == 2) {
      return const _PasswordStrength(score: 0.50, label: 'Fair');
    }
    if (points == 3) {
      return const _PasswordStrength(score: 0.75, label: 'Good');
    }
    return const _PasswordStrength(score: 1.0, label: 'Strong');
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _errorBanner = null;
      _contactError = null;
      _nameFieldError = null;
      _emailFieldError = null;
      _phoneFieldError = null;
      _passwordFieldError = null;
      _cityFieldError = null;
    });

    final formValid = _formKey.currentState?.validate() ?? false;
    final email = _emailController.text.trim();
    final phone = _phoneController.text.trim();

    if (email.isEmpty && phone.isEmpty) {
      setState(() {
        _contactError = 'Please provide at least an email address or a phone number.';
      });
      return;
    }

    if (!formValid) return;

    setState(() => _isSubmitting = true);

    try {
      final authRepo = ref.read(authRepositoryProvider);
      final response = await authRepo.register(
        fullName: _fullNameController.text.trim(),
        email: email.isEmpty ? null : email,
        phone: phone.isEmpty ? null : phone,
        password: _passwordController.text,
        city: _cityController.text.trim().isEmpty
            ? null
            : _cityController.text.trim(),
      );

      await ref.read(sessionControllerProvider.notifier).setSignedIn(
            user: response.user,
            accessToken: response.accessToken,
            refreshToken: response.refreshToken,
          );
      ref.read(shellRoleProvider.notifier).state = ShellRole.applicant;

      if (mounted) {
        context.go(AppRoutes.homeForRole(response.user.role));
      }
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _nameFieldError = e.fieldError('full_name');
        _emailFieldError = e.fieldError('email');
        _phoneFieldError = e.fieldError('phone');
        _passwordFieldError = e.fieldError('password');
        _cityFieldError = e.fieldError('city');
        _errorBanner = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorBanner = 'Unable to complete registration. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 840;

    return Scaffold(
      body: isDesktop
          ? Row(
              children: [
                const Expanded(flex: 5, child: _RegisterBrandPanel(isCompact: false)),
                Expanded(
                  flex: 6,
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(32),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 480),
                        child: _buildFormCard(context),
                      ),
                    ),
                  ),
                ),
              ],
            )
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _RegisterBrandPanel(isCompact: true),
                  Transform.translate(
                    offset: const Offset(0, -28),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Theme.of(context).scaffoldBackgroundColor,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                      ),
                      padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
                      child: _buildFormCard(context),
                    ),
                  ),
                ],
              ),
            ),
    );
  }

  Widget _buildFormCard(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final strength = _evaluateStrength(_passwordController.text);

    Color strengthColor;
    if (strength.score <= 0.25) {
      strengthColor = appTheme.statusObjectionRaised;
    } else if (strength.score <= 0.50) {
      strengthColor = appTheme.statusPendingReview;
    } else if (strength.score <= 0.75) {
      strengthColor = appTheme.statusSubmitted;
    } else {
      strengthColor = appTheme.statusApproved;
    }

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
              'Create applicant account',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Register to submit an assistance request and track your case.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.textTheme.bodySmall?.color,
              ),
            ),
            const SizedBox(height: 16),
            // Clear NGO-only volunteer/staff account notice
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: appTheme.primarySoft.withOpacity(0.55),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.primary.withOpacity(0.25),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 18,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'For applicants only. Volunteer and NGO staff accounts are created by the organization.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.textTheme.bodyMedium?.color,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_errorBanner != null || _contactError != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: appTheme.statusObjectionRaised.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: appTheme.statusObjectionRaised.withOpacity(0.4),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 20,
                      color: appTheme.statusObjectionRaised,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _contactError ?? _errorBanner!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: appTheme.statusObjectionRaised,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            AppTextField(
              controller: _fullNameController,
              label: 'Full name',
              hintText: 'e.g. Ayesha Siddiqui',
              prefixIcon: Icons.person_outline_rounded,
              textInputAction: TextInputAction.next,
              enabled: !_isSubmitting,
              errorText: _nameFieldError,
              validator: (val) {
                final trimmed = val?.trim() ?? '';
                if (trimmed.isEmpty) return 'Please enter your full name.';
                if (trimmed.length < 2) {
                  return 'Name must be at least 2 characters.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _phoneController,
              label: 'Phone number (or email below)',
              hintText: 'e.g. +923001234567 or 03001234567',
              prefixIcon: Icons.phone_outlined,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.next,
              enabled: !_isSubmitting,
              errorText: _phoneFieldError,
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _emailController,
              label: 'Email address (optional if phone given)',
              hintText: 'e.g. ayesha@example.com',
              prefixIcon: Icons.email_outlined,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              enabled: !_isSubmitting,
              errorText: _emailFieldError,
              validator: (val) {
                final trimmed = val?.trim() ?? '';
                if (trimmed.isNotEmpty && !trimmed.contains('@')) {
                  return 'Please enter a valid email address.';
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            AppTextField(
              controller: _passwordController,
              label: 'Password',
              hintText: 'Minimum 6 characters',
              prefixIcon: Icons.lock_outline_rounded,
              isPassword: true,
              textInputAction: TextInputAction.next,
              enabled: !_isSubmitting,
              errorText: _passwordFieldError,
              onChanged: (_) => setState(() {}),
              validator: (val) {
                if (val == null || val.isEmpty) {
                  return 'Please choose a password.';
                }
                if (val.length < 6) {
                  return 'Password must be at least 6 characters.';
                }
                return null;
              },
            ),
            if (_passwordController.text.isNotEmpty) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: strength.score,
                        minHeight: 6,
                        backgroundColor: appTheme.borderColor,
                        valueColor: AlwaysStoppedAnimation<Color>(strengthColor),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    strength.label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: strengthColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            AppTextField(
              controller: _cityController,
              label: 'City (optional)',
              hintText: 'e.g. Karachi, Lahore, Islamabad',
              prefixIcon: Icons.location_city_outlined,
              textInputAction: TextInputAction.done,
              enabled: !_isSubmitting,
              errorText: _cityFieldError,
              onSubmitted: (_) => _submit(),
            ),
            const SizedBox(height: 24),
            AppButton(
              label: 'Create account',
              isLoading: _isSubmitting,
              onPressed: _isSubmitting ? null : _submit,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Already registered?',
                  style: theme.textTheme.bodySmall,
                ),
                TextButton(
                  onPressed: _isSubmitting
                      ? null
                      : () => context.go(AppRoutes.login),
                  child: const Text('Sign in'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PasswordStrength {
  const _PasswordStrength({required this.score, required this.label});
  final double score;
  final String label;
}

class _RegisterBrandPanel extends StatelessWidget {
  const _RegisterBrandPanel({required this.isCompact});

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
              'Join RaahAI',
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
              'Fast, transparent humanitarian support',
              style: theme.textTheme.titleSmall?.copyWith(
                color: Colors.white.withOpacity(0.92),
                fontWeight: FontWeight.w600,
              ),
            ),
            if (!isCompact) ...[
              const SizedBox(height: 16),
              Text(
                'Create your applicant account to submit requests in English, Urdu, or Roman Urdu and follow every update.',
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
