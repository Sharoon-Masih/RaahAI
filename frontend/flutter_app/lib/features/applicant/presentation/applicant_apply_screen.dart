import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/step_indicator.dart';
import '../../auth/application/session_controller.dart';
import '../application/applicant_home_controller.dart';
import '../data/applicant_repository.dart';
import '../data/models/application_enums.dart';
import '../data/models/application_models.dart';
import 'widgets/application_form_widgets.dart';

enum ApplyMode { freeText, structuredForm }

/// Submit Application screen (`/applicant/apply` or public `/apply`) supporting:
/// 1) "Describe in your own words" (English, Urdu, or Roman Urdu free text)
/// 2) "Fill a form" (4-step flow: Who, Where, What you need, Review)
class ApplicantApplyScreen extends ConsumerStatefulWidget {
  const ApplicantApplyScreen({super.key, this.isPublicMode = false});

  final bool isPublicMode;

  @override
  ConsumerState<ApplicantApplyScreen> createState() =>
      _ApplicantApplyScreenState();
}

class _ApplicantApplyScreenState extends ConsumerState<ApplicantApplyScreen> {
  final _freeTextFormKey = GlobalKey<FormState>();
  final _stepFormKeys = List.generate(3, (_) => GlobalKey<FormState>());

  final _rawInputController = TextEditingController();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _incomeController = TextEditingController(text: '0');
  final _descriptionController = TextEditingController();

  ApplyMode _mode = ApplyMode.freeText;
  bool _isUrdu = false;
  int _currentStep = 0;
  CrisisType? _selectedCrisis;
  int _familySize = 4;
  String? _crisisError;
  String? _errorBanner;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(sessionControllerProvider).user;
    if (user != null) {
      _nameController.text = user.fullName;
      _phoneController.text = user.phone ?? '';
      _locationController.text = user.city ?? '';
    }
  }

  @override
  void dispose() {
    _rawInputController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _incomeController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  void _nextStep() {
    setState(() {
      _crisisError = null;
      _errorBanner = null;
    });

    if (_currentStep < 3) {
      final valid = _stepFormKeys[_currentStep].currentState?.validate() ?? true;
      if (!valid) return;

      if (_currentStep == 2 && _selectedCrisis == null) {
        setState(() => _crisisError = 'Please select a crisis category.');
        return;
      }

      setState(() => _currentStep++);
    }
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _errorBanner = null;
      _crisisError = null;
    });

    late final SubmitApplicationInput input;

    if (_mode == ApplyMode.freeText) {
      if (!(_freeTextFormKey.currentState?.validate() ?? false)) return;
      input = SubmitApplicationInput(
        rawInput: _rawInputController.text.trim(),
        applicantName: widget.isPublicMode && _nameController.text.trim().isNotEmpty
            ? _nameController.text.trim()
            : null,
        phone: widget.isPublicMode ? _phoneController.text.trim() : null,
        locationText:
            widget.isPublicMode ? _locationController.text.trim() : null,
      );
    } else {
      if (_selectedCrisis == null) {
        setState(() {
          _currentStep = 2;
          _crisisError = 'Please select a crisis category.';
        });
        return;
      }
      final income = int.tryParse(_incomeController.text.trim()) ?? 0;
      input = SubmitApplicationInput(
        applicantName: _nameController.text.trim(),
        phone: _phoneController.text.trim(),
        locationText: _locationController.text.trim(),
        crisisType: _selectedCrisis,
        familySize: _familySize,
        incomeMonthly: income < 0 ? 0 : income,
        description: _descriptionController.text.trim(),
      );
    }

    setState(() => _isSubmitting = true);

    try {
      final repo = ref.read(applicantRepositoryProvider);
      final result = widget.isPublicMode
          ? await repo.submitPublicApplication(input)
          : await repo.submitApplication(input);
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      if (!widget.isPublicMode) {
        unawaited(
          ref
              .read(applicantHomeControllerProvider.notifier)
              .load(showLoading: false),
        );
      }
      await _showSuccessConfirmation(result);
    } on AppException catch (e) {
      if (!mounted) return;
      final friendlyMsg = switch (e) {
        ConflictException() =>
          e.message.isNotEmpty
              ? e.message
              : 'A similar application was recently submitted. Please check My Cases.',
        NoNetworkException() || RequestTimeoutException() =>
          'You appear to be offline. Your details are kept here — please check your connection and try again.',
        _ => e.message,
      };
      setState(() {
        _isSubmitting = false;
        _errorBanner = friendlyMsg;
      });
      AppSnackbar.showError(context, friendlyMsg);
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _errorBanner = 'Unable to submit application right now.';
      });
      AppSnackbar.showError(context, 'Unable to submit application right now.');
    }
  }

  Future<void> _showSuccessConfirmation(SubmitApplicationResult result) async {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: appTheme.statusApproved.withOpacity(0.14),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.celebration_rounded,
                size: 36,
                color: appTheme.statusApproved,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Application Submitted!',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              widget.isPublicMode && result.message.isNotEmpty
                  ? result.message
                  : 'Our AI is reviewing your request',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.textTheme.bodySmall?.color,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: appTheme.primarySoft.withOpacity(0.5),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: theme.colorScheme.primary.withOpacity(0.3),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: SelectableText(
                      result.ticketId,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    tooltip: 'Copy ticket ID',
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: result.ticketId));
                      AppSnackbar.showSuccess(ctx, 'Ticket ID copied.');
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          if (widget.isPublicMode) ...[
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                context.go(AppRoutes.login);
              },
              child: const Text('Done'),
            ),
            AppButton(
              label: 'Register to track',
              fullWidth: false,
              onPressed: () {
                Navigator.of(ctx).pop();
                context.go(AppRoutes.register);
              },
            ),
          ] else
            AppButton(
              label: 'Open case detail',
              fullWidth: false,
              onPressed: () {
                Navigator.of(ctx).pop();
                context.go(AppRoutes.applicantCaseDetailPath(result.applicationId));
              },
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Directionality(
      textDirection: _isUrdu ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        appBar: AppBar(
          leading: widget.isPublicMode
              ? IconButton(
                  tooltip: 'Back to login',
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => context.go(AppRoutes.login),
                )
              : null,
          title: Text(
            _isUrdu ? 'مدد کی درخواست' : 'Apply for Assistance',
            style: _isUrdu
                ? AppTypography.urdu(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: theme.textTheme.titleLarge?.color,
                  )
                : null,
          ),
          actions: [
            TextButton(
              onPressed: () => setState(() => _isUrdu = !_isUrdu),
              child: Text(_isUrdu ? 'English' : 'اردو'),
            ),
            const SizedBox(width: 8),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  SegmentedButton<ApplyMode>(
                    segments: const [
                      ButtonSegment<ApplyMode>(
                        value: ApplyMode.freeText,
                        icon: Icon(Icons.chat_bubble_outline_rounded, size: 18),
                        label: Text('Describe in your own words'),
                      ),
                      ButtonSegment<ApplyMode>(
                        value: ApplyMode.structuredForm,
                        icon: Icon(Icons.assignment_outlined, size: 18),
                        label: Text('Fill a form'),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: _isSubmitting
                        ? null
                        : (selection) {
                            setState(() {
                              _mode = selection.first;
                              _errorBanner = null;
                            });
                          },
                  ),
                  if (_errorBanner != null) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: appTheme.statusObjectionRaised.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: appTheme.statusObjectionRaised.withOpacity(0.4),
                        ),
                      ),
                      child: Text(
                        _errorBanner!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: appTheme.statusObjectionRaised,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  if (_mode == ApplyMode.freeText)
                    _buildFreeTextMode(theme, appTheme)
                  else
                    _buildStructuredFormMode(theme, appTheme),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFreeTextMode(ThemeData theme, AppThemeExtension appTheme) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Form(
        key: _freeTextFormKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _isUrdu
                  ? 'اپنی صورتحال اپنے الفاظ میں لکھیں'
                  : 'Write in English, Urdu, or Roman Urdu',
              style: _isUrdu
                  ? AppTypography.urdu(
                      fontWeight: FontWeight.w700,
                      color: theme.textTheme.titleMedium?.color,
                    )
                  : theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
            ),
            const SizedBox(height: 6),
            Text(
              'Include your name, phone number, area/city, family size, and what urgent help you need.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (widget.isPublicMode) ...[
              AppTextField(
                controller: _nameController,
                label: 'Full name (optional)',
                hintText: 'e.g. Fatima Zahra',
                prefixIcon: Icons.person_outline_rounded,
                enabled: !_isSubmitting,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _phoneController,
                label: 'Contact phone',
                hintText: 'e.g. 03001234567 or +923001234567',
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
                enabled: !_isSubmitting,
                validator: (v) => (v == null || v.trim().length < 7)
                    ? 'Enter a valid phone number.'
                    : null,
              ),
              const SizedBox(height: 12),
              AppTextField(
                controller: _locationController,
                label: 'Area & city',
                hintText: 'e.g. Orangi Town, Karachi',
                prefixIcon: Icons.location_on_outlined,
                enabled: !_isSubmitting,
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Please enter your area and city.'
                    : null,
              ),
              const SizedBox(height: 12),
            ],
            AppTextField(
              controller: _rawInputController,
              label: 'Your situation',
              hintText:
                  'Example (Roman Urdu): Mera naam Fatima hai, phone 0300-1234567, Sector 4 North Karachi. Ghar mein 5 afraad hain, aamdani 0 hai, rashan aur dawai ki zaroorat hai.',
              maxLines: 6,
              enabled: !_isSubmitting,
              validator: (val) {
                final trimmed = val?.trim() ?? '';
                if (trimmed.length < 15) {
                  return 'Please describe your situation in at least 15 characters.';
                }
                if (trimmed.length > 10000) {
                  return 'Text is too long (maximum 10,000 characters).';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            AppButton(
              label: 'Submit application',
              isLoading: _isSubmitting,
              onPressed: _isSubmitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStructuredFormMode(
    ThemeData theme,
    AppThemeExtension appTheme,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StepIndicator(
            currentStep: _currentStep,
            steps: const ['Who', 'Where', 'Need', 'Review'],
            onStepTapped: (idx) {
              if (!_isSubmitting && idx < _currentStep) {
                setState(() => _currentStep = idx);
              }
            },
          ),
          const SizedBox(height: 24),
          if (_currentStep == 0)
            Form(
              key: _stepFormKeys[0],
              child: Column(
                children: [
                  AppTextField(
                    controller: _nameController,
                    label: 'Applicant full name',
                    hintText: 'e.g. Fatima Zahra',
                    prefixIcon: Icons.person_outline_rounded,
                    enabled: !_isSubmitting,
                    validator: (v) => (v == null || v.trim().length < 2)
                        ? 'Enter applicant name (min 2 characters).'
                        : null,
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _phoneController,
                    label: 'Contact phone',
                    hintText: 'e.g. +923001112233 or 03001112233',
                    prefixIcon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    enabled: !_isSubmitting,
                    validator: (v) => (v == null || v.trim().length < 7)
                        ? 'Enter a valid phone number.'
                        : null,
                  ),
                ],
              ),
            )
          else if (_currentStep == 1)
            Form(
              key: _stepFormKeys[1],
              child: AppTextField(
                controller: _locationController,
                label: 'Area, street & city',
                hintText: 'e.g. Sector 4, North Karachi / Orangi Town',
                prefixIcon: Icons.location_on_outlined,
                maxLines: 2,
                enabled: !_isSubmitting,
                validator: (v) => (v == null || v.trim().length < 3)
                    ? 'Please enter your area and city.'
                    : null,
              ),
            )
          else if (_currentStep == 2)
            Form(
              key: _stepFormKeys[2],
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Select crisis type',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  CrisisTypeCards(
                    selected: _selectedCrisis,
                    errorText: _crisisError,
                    onSelected: (type) => setState(() {
                      _selectedCrisis = type;
                      _crisisError = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  FamilySizeStepper(
                    value: _familySize,
                    onChanged: (val) => setState(() => _familySize = val),
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _incomeController,
                    label: 'Monthly household income (PKR)',
                    hintText: '0 if currently unemployed',
                    prefixIcon: Icons.payments_outlined,
                    keyboardType: TextInputType.number,
                    enabled: !_isSubmitting,
                    validator: (v) {
                      final parsed = int.tryParse((v ?? '').trim());
                      if (parsed == null || parsed < 0) {
                        return 'Enter 0 or a valid positive amount.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  AppTextField(
                    controller: _descriptionController,
                    label: 'Details (English, Urdu, or Roman Urdu)',
                    hintText:
                        'Misaal: Ghar mein rashan khatam hai, bachay bhookay hain / Urgent insulin needed.',
                    maxLines: 4,
                    enabled: !_isSubmitting,
                    validator: (v) {
                      final trimmed = (v ?? '').trim();
                      if (trimmed.length < 10) {
                        return 'Please add at least 10 characters describing your need.';
                      }
                      if (trimmed.length > 8000) {
                        return 'Description is too long (maximum 8,000 characters).';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            )
          else
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Review your request',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                _ReviewRow(label: 'Name', value: _nameController.text.trim()),
                _ReviewRow(label: 'Phone', value: _phoneController.text.trim()),
                _ReviewRow(
                  label: 'Location',
                  value: _locationController.text.trim(),
                ),
                _ReviewRow(
                  label: 'Crisis type',
                  value: _selectedCrisis?.displayLabel ?? '-',
                ),
                _ReviewRow(label: 'Family size', value: '$_familySize'),
                _ReviewRow(
                  label: 'Monthly income',
                  value: 'PKR ${_incomeController.text.trim()}',
                ),
                _ReviewRow(
                  label: 'Details',
                  value: _descriptionController.text.trim(),
                ),
              ],
            ),
          const SizedBox(height: 24),
          Row(
            children: [
              if (_currentStep > 0) ...[
                Expanded(
                  child: AppButton(
                    label: 'Back',
                    variant: AppButtonVariant.secondary,
                    onPressed: _isSubmitting
                        ? null
                        : () => setState(() => _currentStep--),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: _currentStep < 3
                    ? AppButton(
                        label: 'Continue',
                        onPressed: _isSubmitting ? null : _nextStep,
                      )
                    : AppButton(
                        label: 'Submit application',
                        isLoading: _isSubmitting,
                        onPressed: _isSubmitting ? null : _submit,
                      ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium,
            ),
          ),
        ],
      ),
    );
  }
}
