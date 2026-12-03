import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/network/app_exception.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../application/applicant_home_controller.dart';
import '../application/case_detail_controller.dart';
import '../data/applicant_repository.dart';
import '../data/models/application_enums.dart';
import '../data/models/application_models.dart';
import 'widgets/application_form_widgets.dart';

/// Edit & Resubmit screen (`/applicant/cases/:id/resubmit`) for `OBJECTION_RAISED` cases.
/// Reuses T4.3 form widgets (`CrisisTypeCards`, `FamilySizeStepper`), pins objection
/// reasons at the top, shows resubmission count, and sends `PATCH /applications/{id}/resubmit`.
class ApplicantResubmitScreen extends ConsumerStatefulWidget {
  const ApplicantResubmitScreen({
    super.key,
    required this.applicationId,
  });

  final String applicationId;

  @override
  ConsumerState<ApplicantResubmitScreen> createState() =>
      _ApplicantResubmitScreenState();
}

class _ApplicantResubmitScreenState
    extends ConsumerState<ApplicantResubmitScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _incomeController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _clarificationController = TextEditingController();

  CrisisType? _selectedCrisis;
  int _familySize = 1;
  bool _seeded = false;
  bool _isSubmitting = false;
  String? _errorBanner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final detailState = ref.read(
        applicantCaseDetailControllerProvider(widget.applicationId),
      );
      if (detailState.detail == null && !detailState.isLoading) {
        ref
            .read(
              applicantCaseDetailControllerProvider(widget.applicationId)
                  .notifier,
            )
            .load();
      } else if (detailState.detail != null) {
        _seedForm(detailState.detail!);
      }
    });
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _incomeController.dispose();
    _descriptionController.dispose();
    _clarificationController.dispose();
    super.dispose();
  }

  void _seedForm(ApplicationDetail detail) {
    if (_seeded) return;
    _seeded = true;
    _nameController.text = detail.applicantName ?? '';
    _phoneController.text = detail.phone ?? '';
    _locationController.text =
        detail.locationNormalized ?? detail.locationRaw ?? '';
    _selectedCrisis = detail.crisisType;
    _familySize = detail.familySize.clamp(1, 30);
    _incomeController.text = '${detail.incomeMonthly}';
    _descriptionController.text = detail.descriptionOriginal.isNotEmpty
        ? detail.descriptionOriginal
        : detail.rawInput;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    FocusScope.of(context).unfocus();
    setState(() => _errorBanner = null);

    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSubmitting = true);

    try {
      final income = int.tryParse(_incomeController.text.trim()) ?? 0;
      await ref.read(applicantRepositoryProvider).resubmitApplication(
            widget.applicationId,
            ResubmitApplicationInput(
              applicantName: _nameController.text.trim(),
              phone: _phoneController.text.trim(),
              locationText: _locationController.text.trim(),
              crisisType: _selectedCrisis,
              familySize: _familySize,
              incomeMonthly: income < 0 ? 0 : income,
              description: _descriptionController.text.trim(),
              clarificationNote: _clarificationController.text.trim(),
            ),
          );

      if (!mounted) return;
      unawaited(
        ref
            .read(
              applicantCaseDetailControllerProvider(widget.applicationId)
                  .notifier,
            )
            .load(showLoading: false),
      );
      unawaited(
        ref.read(applicantHomeControllerProvider.notifier).load(showLoading: false),
      );
      AppSnackbar.showSuccess(
        context,
        'Application resubmitted. Our AI is reviewing your update.',
      );
      context.go(AppRoutes.applicantCaseDetailPath(widget.applicationId));
    } on AppException catch (e) {
      if (!mounted) return;
      final friendlyMsg = switch (e) {
        NoNetworkException() || RequestTimeoutException() =>
          'You appear to be offline. Your updates are kept here — please check your connection and try again.',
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
        _errorBanner = 'Unable to resubmit right now. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final detailState = ref.watch(
      applicantCaseDetailControllerProvider(widget.applicationId),
    );
    final detail = detailState.detail;

    if (detail != null && !_seeded) {
      _seedForm(detail);
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(
          detail != null ? 'Update ${detail.ticketId}' : 'Update Application',
        ),
      ),
      body: SafeArea(
        child: _buildBody(context, detailState),
      ),
    );
  }

  Widget _buildBody(BuildContext context, ApplicantCaseDetailState state) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    if (state.isLoading && state.detail == null) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Column(
          children: [
            SkeletonCard(height: 120),
            SizedBox(height: 12),
            SkeletonCard(height: 260),
          ],
        ),
      );
    }

    if (state.error != null && state.detail == null) {
      final err = state.error!;
      if (err is ForbiddenException || err is NotFoundException) {
        return EmptyState(
          icon: err is ForbiddenException
              ? Icons.lock_outline_rounded
              : Icons.search_off_rounded,
          title: err is ForbiddenException
              ? 'Access Denied'
              : 'Case Not Found',
          message: err is ForbiddenException
              ? 'You do not have permission to update this application.'
              : 'This application was not found or belongs to another account.',
          actionLabel: 'Back to My Cases',
          onActionPressed: () => context.go(AppRoutes.applicantCases),
        );
      }
      return ErrorState(
        message: err.message,
        onRetry: () => ref
            .read(
              applicantCaseDetailControllerProvider(widget.applicationId)
                  .notifier,
            )
            .load(),
      );
    }

    final detail = state.detail;
    if (detail == null) {
      return EmptyState(
        title: 'Case not found',
        message: 'Could not load application for resubmission.',
        actionLabel: 'Back to My Cases',
        onActionPressed: () => context.go(AppRoutes.applicantCases),
      );
    }

    final danger = appTheme.statusObjectionRaised;
    final sourceLabel = detail.objectionSource == ObjectionSource.reception
        ? 'Reception team'
        : 'AI review';

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // Pinned Objection Reasons & Resubmission Count
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: danger.withOpacity(0.08),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: danger.withOpacity(0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.edit_note_rounded, color: danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Requested updates ($sourceLabel)',
                          style: theme.textTheme.titleSmall?.copyWith(
                            color: danger,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Resubmissions: ${detail.resubmissionCount}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (detail.objectionReasons.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    ...detail.objectionReasons.map(
                      (r) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text('• $r', style: theme.textTheme.bodyMedium),
                      ),
                    ),
                  ],
                ],
              ),
            ),

            if (_errorBanner != null) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: danger.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: danger.withOpacity(0.4)),
                ),
                child: Text(
                  _errorBanner!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),

            // Editable Prefilled Form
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
                      controller: _clarificationController,
                      label: 'What did you change or clarify?',
                      hintText:
                          'e.g. Added exact street number and confirmed monthly income.',
                      maxLines: 3,
                      enabled: !_isSubmitting,
                      validator: (v) {
                        if (v == null || v.trim().length < 5) {
                          return 'Please briefly explain what you updated (min 5 characters).';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 16),
                    AppTextField(
                      controller: _nameController,
                      label: 'Applicant full name',
                      prefixIcon: Icons.person_outline_rounded,
                      enabled: !_isSubmitting,
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _phoneController,
                      label: 'Contact phone',
                      prefixIcon: Icons.phone_outlined,
                      keyboardType: TextInputType.phone,
                      enabled: !_isSubmitting,
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _locationController,
                      label: 'Area, street & city',
                      prefixIcon: Icons.location_on_outlined,
                      maxLines: 2,
                      enabled: !_isSubmitting,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Crisis type',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    CrisisTypeCards(
                      selected: _selectedCrisis,
                      onSelected: (type) {
                        if (!_isSubmitting) {
                          setState(() => _selectedCrisis = type);
                        }
                      },
                    ),
                    const SizedBox(height: 16),
                    FamilySizeStepper(
                      value: _familySize,
                      onChanged: (val) {
                        if (!_isSubmitting) {
                          setState(() => _familySize = val);
                        }
                      },
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _incomeController,
                      label: 'Monthly household income (PKR)',
                      prefixIcon: Icons.payments_outlined,
                      keyboardType: TextInputType.number,
                      enabled: !_isSubmitting,
                    ),
                    const SizedBox(height: 14),
                    AppTextField(
                      controller: _descriptionController,
                      label: 'Details',
                      maxLines: 4,
                      enabled: !_isSubmitting,
                    ),
                    const SizedBox(height: 24),
                    AppButton(
                      label: 'Resubmit application',
                      isLoading: _isSubmitting,
                      onPressed: _isSubmitting ? null : _submit,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
