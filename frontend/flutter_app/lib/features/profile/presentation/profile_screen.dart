import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/config/app_config.dart';
import '../../../core/network/app_exception.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/theme/theme_mode_controller.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/avatar.dart';
import '../../../core/widgets/confirm_dialog.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/section_header.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../../auth/application/logout_controller.dart';
import '../../auth/application/session_controller.dart';
import '../../auth/data/auth_repository.dart';
import '../../auth/data/models/user_model.dart';

/// Shared Profile screen accessible to all signed-in roles (`/profile`).
/// Displays user card (avatar initials, name, role badge, city), editable fields
/// via `PATCH /users/me`, theme mode toggle, sign-out button, and app version.
class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  final _fullNameController = TextEditingController();
  final _cityController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();

  bool _isRefreshing = false;
  bool _isSaving = false;
  AppException? _loadError;
  String? _nameError;
  String? _cityError;
  String? _phoneError;
  String? _emailError;
  String? _seededUserId;

  @override
  void initState() {
    super.initState();
    final user = ref.read(sessionControllerProvider).user;
    if (user != null) {
      _populateFields(user);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refreshProfile();
    });
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _cityController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _populateFields(User user) {
    _seededUserId = user.id;
    _fullNameController.text = user.fullName;
    _cityController.text = user.city ?? '';
    _phoneController.text = user.phone ?? '';
    _emailController.text = user.email ?? '';
  }

  Future<void> _refreshProfile() async {
    final hasCachedUser = ref.read(sessionControllerProvider).user != null;
    setState(() {
      _isRefreshing = !hasCachedUser;
      _loadError = null;
    });

    try {
      final freshUser = await ref.read(authRepositoryProvider).getMe();
      if (!mounted) return;
      ref.read(sessionControllerProvider.notifier).updateUser(freshUser);
      _populateFields(freshUser);
      setState(() => _isRefreshing = false);
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _isRefreshing = false;
        if (!hasCachedUser) {
          _loadError = e;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _isRefreshing = false);
    }
  }

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _nameError = null;
      _cityError = null;
      _phoneError = null;
      _emailError = null;
    });

    if (!(_formKey.currentState?.validate() ?? false)) return;

    final phoneText = _phoneController.text.trim();
    final emailText = _emailController.text.trim();
    if (phoneText.isEmpty && emailText.isEmpty) {
      AppSnackbar.showWarning(
        context,
        'Please keep at least a phone number or an email address.',
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final updated = await ref.read(authRepositoryProvider).updateMe(
            fullName: _fullNameController.text.trim(),
            city: _cityController.text.trim(),
            phone: phoneText.isEmpty ? null : phoneText,
            email: emailText.isEmpty ? null : emailText,
          );

      if (!mounted) return;
      ref.read(sessionControllerProvider.notifier).updateUser(updated);
      _populateFields(updated);
      setState(() => _isSaving = false);
      AppSnackbar.showSuccess(context, 'Profile updated successfully.');
    } on AppException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _nameError = e.fieldError('full_name');
        _cityError = e.fieldError('city');
        _phoneError = e.fieldError('phone');
        _emailError = e.fieldError('email');
      });
      AppSnackbar.showError(context, e.message);
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      AppSnackbar.showError(context, 'Unable to update profile right now.');
    }
  }

  Future<void> _confirmSignOut() async {
    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Sign out?',
      content: 'You will need to sign in again to access your RaahAI account.',
      confirmLabel: 'Sign out',
      isDanger: true,
    );
    if (confirmed == true && mounted) {
      await ref.read(logoutControllerProvider.notifier).logout();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final session = ref.watch(sessionControllerProvider);
    final user = session.user;
    final themeMode = ref.watch(themeModeProvider);
    final isLoggingOut = ref.watch(logoutControllerProvider);

    if (user != null && _seededUserId != user.id) {
      _populateFields(user);
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profile'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh profile',
            onPressed: _isRefreshing || _isSaving ? null : _refreshProfile,
          ),
        ],
      ),
      body: SafeArea(
        child: _buildBody(
          context: context,
          theme: theme,
          appTheme: appTheme,
          user: user,
          themeMode: themeMode,
          isLoggingOut: isLoggingOut,
        ),
      ),
    );
  }

  Widget _buildBody({
    required BuildContext context,
    required ThemeData theme,
    required AppThemeExtension appTheme,
    required User? user,
    required ThemeMode themeMode,
    required bool isLoggingOut,
  }) {
    if (_isRefreshing && user == null) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: Column(
          children: [
            SkeletonCard(height: 110),
            SizedBox(height: 16),
            SkeletonCard(height: 220),
          ],
        ),
      );
    }

    if (_loadError != null && user == null) {
      return ErrorState(
        message: _loadError!.message,
        onRetry: _refreshProfile,
      );
    }

    if (user == null) {
      return EmptyState(
        title: 'Profile unavailable',
        message: 'Sign in to view and manage your account details.',
        actionLabel: 'Retry',
        onActionPressed: _refreshProfile,
      );
    }

    return RefreshIndicator(
      onRefresh: _refreshProfile,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // User Summary Card
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: appTheme.borderColor),
                ),
                child: Row(
                  children: [
                    Avatar(
                      name: user.fullName,
                      radius: 28,
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user.fullName,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              _RoleBadge(role: user.role),
                              if (user.city != null &&
                                  user.city!.trim().isNotEmpty)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.location_on_outlined,
                                      size: 14,
                                      color: theme.textTheme.bodySmall?.color,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      user.city!,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // Editable Account Details
              const SectionHeader(
                title: 'Account Details',
                subtitle: 'Update your contact information',
              ),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: appTheme.borderColor),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppTextField(
                        controller: _fullNameController,
                        label: 'Full name',
                        prefixIcon: Icons.person_outline_rounded,
                        textInputAction: TextInputAction.next,
                        enabled: !_isSaving && !isLoggingOut,
                        errorText: _nameError,
                        validator: (val) {
                          final trimmed = val?.trim() ?? '';
                          if (trimmed.length < 2) {
                            return 'Name must be at least 2 characters.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      AppTextField(
                        controller: _cityController,
                        label: 'City',
                        hintText: 'e.g. Karachi, Lahore, Islamabad',
                        prefixIcon: Icons.location_city_outlined,
                        textInputAction: TextInputAction.next,
                        enabled: !_isSaving && !isLoggingOut,
                        errorText: _cityError,
                      ),
                      const SizedBox(height: 14),
                      AppTextField(
                        controller: _phoneController,
                        label: 'Phone number',
                        prefixIcon: Icons.phone_outlined,
                        keyboardType: TextInputType.phone,
                        textInputAction: TextInputAction.next,
                        enabled: !_isSaving && !isLoggingOut,
                        errorText: _phoneError,
                      ),
                      const SizedBox(height: 14),
                      AppTextField(
                        controller: _emailController,
                        label: 'Email address',
                        prefixIcon: Icons.email_outlined,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        enabled: !_isSaving && !isLoggingOut,
                        errorText: _emailError,
                        validator: (val) {
                          final trimmed = val?.trim() ?? '';
                          if (trimmed.isNotEmpty && !trimmed.contains('@')) {
                            return 'Please enter a valid email address.';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      AppButton(
                        label: 'Save changes',
                        isLoading: _isSaving,
                        onPressed:
                            _isSaving || isLoggingOut ? null : _saveProfile,
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),

              // Appearance / Theme Mode Toggle
              const SectionHeader(
                title: 'Appearance',
                subtitle: 'Choose light, dark, or system theme',
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: appTheme.borderColor),
                ),
                child: SegmentedButton<ThemeMode>(
                  segments: const [
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.system,
                      icon: Icon(Icons.brightness_auto_rounded, size: 18),
                      label: Text('System'),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.light,
                      icon: Icon(Icons.light_mode_rounded, size: 18),
                      label: Text('Light'),
                    ),
                    ButtonSegment<ThemeMode>(
                      value: ThemeMode.dark,
                      icon: Icon(Icons.dark_mode_rounded, size: 18),
                      label: Text('Dark'),
                    ),
                  ],
                  selected: {themeMode},
                  onSelectionChanged: (selection) {
                    ref
                        .read(themeModeProvider.notifier)
                        .setThemeMode(selection.first);
                  },
                ),
              ),
              const SizedBox(height: 24),

              // Sign out
              AppButton(
                label: 'Sign out',
                icon: Icons.logout_rounded,
                variant: AppButtonVariant.danger,
                isLoading: isLoggingOut,
                onPressed: isLoggingOut ? null : _confirmSignOut,
              ),
              const SizedBox(height: 20),

              // App Version Footer
              Center(
                child: Text(
                  'RaahAI v${AppConfig.appVersion}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleBadge extends StatelessWidget {
  const _RoleBadge({required this.role});

  final UserRole role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    final (Color color, IconData icon) = switch (role) {
      UserRole.applicant => (
          appTheme.statusSubmitted,
          Icons.person_outline_rounded,
        ),
      UserRole.volunteer => (
          theme.colorScheme.primary,
          Icons.local_shipping_outlined,
        ),
      UserRole.reception => (
          appTheme.statusDeliverySubmitted,
          Icons.support_agent_rounded,
        ),
      UserRole.admin => (
          appTheme.aiAccent,
          Icons.admin_panel_settings_outlined,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            role.displayName.toUpperCase(),
            style: theme.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}
