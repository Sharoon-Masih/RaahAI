import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../applicant/data/models/application_enums.dart';
import '../../applicant/data/models/application_models.dart';
import '../../applicant/presentation/widgets/application_form_widgets.dart';
import '../application/reception_walk_in_controller.dart';

enum IntakeMode { structured, rawText }

/// Front-desk walk-in / telephone case intake screen (`/reception/cases/new`).
///
/// Enables receptionists and administrators to register citizen aid applications
/// on behalf of applicants directly into the 5-Agent Antigravity Intelligence pipeline.
class ReceptionWalkInScreen extends ConsumerStatefulWidget {
  const ReceptionWalkInScreen({super.key});

  @override
  ConsumerState<ReceptionWalkInScreen> createState() =>
      _ReceptionWalkInScreenState();
}

class _ReceptionWalkInScreenState extends ConsumerState<ReceptionWalkInScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _incomeController = TextEditingController(text: '0');
  final _descriptionController = TextEditingController();
  final _rawTextController = TextEditingController();

  IntakeMode _mode = IntakeMode.structured;
  CrisisType? _selectedCrisis = CrisisType.food;
  int _familySize = 4;
  bool _isUrduText = false;
  bool _signalMedical = false;
  bool _signalChildren = false;
  bool _signalZeroIncome = false;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _incomeController.dispose();
    _descriptionController.dispose();
    _rawTextController.dispose();
    super.dispose();
  }

  void _resetForm() {
    _formKey.currentState?.reset();
    _nameController.clear();
    _phoneController.clear();
    _locationController.clear();
    _incomeController.text = '0';
    _descriptionController.clear();
    _rawTextController.clear();
    setState(() {
      _selectedCrisis = CrisisType.food;
      _familySize = 4;
      _signalMedical = false;
      _signalChildren = false;
      _signalZeroIncome = false;
    });
    ref.read(receptionWalkInControllerProvider.notifier).reset();
  }

  String _buildAggregatedDescription() {
    final baseDesc = _descriptionController.text.trim();
    final flags = <String>[];
    if (_signalMedical) flags.add('[EMERGENCY: Medical condition flagged]');
    if (_signalChildren) flags.add('[URGENT: Children / infants at risk]');
    if (_signalZeroIncome) {
      flags.add('[CRITICAL: No household income reported]');
    }

    if (flags.isEmpty) return baseDesc;
    return '$baseDesc\n\nPriority Signals: ${flags.join(' ')}'.trim();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();

    if (_mode == IntakeMode.structured) {
      if (!(_formKey.currentState?.validate() ?? false)) {
        return;
      }
    } else {
      if (_rawTextController.text.trim().isEmpty) {
        AppSnackbar.show(
          context,
          message:
              'Please enter the applicant\'s voice transcript or raw message.',
          type: AppSnackbarType.error,
        );
        return;
      }
    }

    final income = int.tryParse(_incomeController.text.trim()) ?? 0;
    final input = _mode == IntakeMode.structured
        ? SubmitApplicationInput(
            applicantName: _nameController.text.trim(),
            phone: _phoneController.text.trim(),
            locationText: _locationController.text.trim(),
            crisisType: _selectedCrisis,
            familySize: _familySize,
            incomeMonthly: income,
            description: _buildAggregatedDescription(),
          )
        : SubmitApplicationInput(
            rawInput: _rawTextController.text.trim(),
            applicantName: _nameController.text.trim().isNotEmpty
                ? _nameController.text.trim()
                : null,
            phone: _phoneController.text.trim().isNotEmpty
                ? _phoneController.text.trim()
                : null,
            locationText: _locationController.text.trim().isNotEmpty
                ? _locationController.text.trim()
                : null,
            crisisType: _selectedCrisis,
            familySize: _familySize,
            incomeMonthly: income,
          );

    final result = await ref
        .read(receptionWalkInControllerProvider.notifier)
        .submitWalkIn(input);

    if (mounted) {
      if (result != null) {
        _showSuccessDialog(result);
      } else {
        final err = ref.read(receptionWalkInControllerProvider).errorMessage;
        AppSnackbar.show(
          context,
          message: err ??
              'Submission failed. Please check form fields and try again.',
          type: AppSnackbarType.error,
        );
      }
    }
  }

  void _showSuccessDialog(SubmitApplicationResult result) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogCtx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: appTheme.statusApproved.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.check_circle_rounded,
                  color: appTheme.statusApproved,
                  size: 28,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  result.isDuplicate
                      ? 'Duplicate Case Flagged'
                      : 'Walk-In Registered',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                result.isDuplicate
                    ? 'This applicant or phone matches an existing application. It has been registered and routed to Triage with a duplicate flag.'
                    : 'The case has been accepted and dispatched to the RaahAI 5-Agent Intelligence Pipeline.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color:
                      theme.textTheme.bodyMedium?.color?.withValues(alpha: 0.8),
                ),
              ),
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: appTheme.borderColor),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TICKET ID',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.textTheme.bodySmall?.color,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          result.ticketId,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 20),
                          tooltip: 'Copy Ticket ID',
                          onPressed: () {
                            Clipboard.setData(
                                ClipboardData(text: result.ticketId));
                            AppSnackbar.show(
                              context,
                              message: 'Ticket ID copied to clipboard.',
                              type: AppSnackbarType.success,
                            );
                          },
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          actions: [
            Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: 'New Walk-In',
                    variant: AppButtonVariant.secondary,
                    onPressed: () {
                      Navigator.of(dialogCtx).pop();
                      _resetForm();
                    },
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AppButton(
                    label: 'View Case',
                    variant: AppButtonVariant.gradientPrimary,
                    onPressed: () {
                      Navigator.of(dialogCtx).pop();
                      context.go(AppRoutes.receptionCaseDetailPath(
                          result.applicationId));
                    },
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final state = ref.watch(receptionWalkInControllerProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('New Walk-In / Telephone Intake'),
        centerTitle: false,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Back to Queue',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go(AppRoutes.receptionCases);
            }
          },
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.refresh_rounded, size: 18),
            label: const Text('Clear'),
            onPressed: state.isSubmitting ? null : _resetForm,
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Form(
            key: _formKey,
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              children: [
                if (state.errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.error.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: theme.colorScheme.error.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: theme.colorScheme.error,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.error,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],

                // Info banner
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primaryContainer
                        .withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(alpha: 0.2),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.record_voice_over_rounded,
                        color: theme.colorScheme.primary,
                        size: 26,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reception Direct Intake',
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: theme.colorScheme.primary,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Register citizen walk-ins or telephone callers. Submissions bypass citizen login and are immediately routed through the 5-Agent Antigravity verification and prioritization pipeline.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.textTheme.bodySmall?.color
                                    ?.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Intake Mode Segmented Switcher
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest
                        .withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: appTheme.borderColor),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: state.isSubmitting
                              ? null
                              : () =>
                                  setState(() => _mode = IntakeMode.structured),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _mode == IntakeMode.structured
                                  ? theme.colorScheme.surface
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _mode == IntakeMode.structured
                                  ? appTheme.cardShadow
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.assignment_outlined,
                                  size: 18,
                                  color: _mode == IntakeMode.structured
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  'Structured Form',
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    fontWeight: _mode == IntakeMode.structured
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    color: _mode == IntakeMode.structured
                                        ? theme.colorScheme.primary
                                        : null,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: state.isSubmitting
                              ? null
                              : () =>
                                  setState(() => _mode = IntakeMode.rawText),
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            decoration: BoxDecoration(
                              color: _mode == IntakeMode.rawText
                                  ? theme.colorScheme.surface
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                              boxShadow: _mode == IntakeMode.rawText
                                  ? appTheme.cardShadow
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.notes_rounded,
                                  size: 18,
                                  color: _mode == IntakeMode.rawText
                                      ? theme.colorScheme.primary
                                      : null,
                                ),
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    'Verbatim Transcript / Audio Notes',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      fontWeight: _mode == IntakeMode.rawText
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: _mode == IntakeMode.rawText
                                          ? theme.colorScheme.primary
                                          : null,
                                    ),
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
                const SizedBox(height: 24),

                // Error alert banner if any
                if (state.errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: appTheme.statusRejected.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: appTheme.statusRejected.withValues(alpha: 0.3),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          color: appTheme.statusRejected,
                          size: 20,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            state.errorMessage!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: appTheme.statusRejected,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                ],

                // Form section
                if (_mode == IntakeMode.structured)
                  _buildStructuredForm(context, theme, appTheme)
                else
                  _buildRawTextForm(context, theme, appTheme),

                const SizedBox(height: 32),

                // Submit button bar
                Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: AppButton(
                        label: state.isSubmitting
                            ? 'Registering Case...'
                            : 'Register & Route to AI Pipeline',
                        variant: AppButtonVariant.gradientPrimary,
                        isLoading: state.isSubmitting,
                        onPressed: state.isSubmitting ? null : _submit,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 1,
                      child: AppButton(
                        label: 'Cancel',
                        variant: AppButtonVariant.secondary,
                        onPressed: state.isSubmitting
                            ? null
                            : () {
                                if (context.canPop()) {
                                  context.pop();
                                } else {
                                  context.go(AppRoutes.receptionCases);
                                }
                              },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 40),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStructuredForm(
    BuildContext context,
    ThemeData theme,
    AppThemeExtension appTheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section: Applicant Details
        Text(
          '1. Citizen Identification',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _nameController,
          label: 'Applicant Full Name *',
          hintText: 'e.g. Muhammad Asif',
          prefixIcon: Icons.person_outline_rounded,
          validator: (value) {
            if (value == null || value.trim().length < 2) {
              return 'Applicant name is required (min 2 characters).';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _phoneController,
          label: 'Contact Phone Number *',
          hintText: '0300 1234567 or +923001234567',
          prefixIcon: Icons.phone_outlined,
          keyboardType: TextInputType.phone,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Phone number is required.';
            }
            final digitsOnly = value.replaceAll(RegExp(r'\D'), '');
            if (digitsOnly.length < 10 || digitsOnly.length > 13) {
              return 'Enter a valid Pakistani phone number (10–12 digits).';
            }
            return null;
          },
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _locationController,
          label: 'Location / City / Area *',
          hintText: 'e.g. Orangi Town Sector 11, Karachi',
          prefixIcon: Icons.location_on_outlined,
          validator: (value) {
            if (value == null || value.trim().length < 3) {
              return 'Please enter applicant\'s city and area.';
            }
            return null;
          },
        ),
        const SizedBox(height: 28),

        // Section: Need & Household
        Text(
          '2. Aid Requisition & Household Profile',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Crisis Category *',
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: theme.textTheme.bodySmall?.color,
          ),
        ),
        const SizedBox(height: 8),
        CrisisTypeCards(
          selected: _selectedCrisis,
          onSelected: (type) => setState(() => _selectedCrisis = type),
        ),
        const SizedBox(height: 16),
        FamilySizeStepper(
          value: _familySize,
          onChanged: (val) => setState(() => _familySize = val),
        ),
        const SizedBox(height: 16),
        AppTextField(
          controller: _incomeController,
          label: 'Estimated Monthly Household Income (PKR) *',
          hintText: '0',
          prefixIcon: Icons.account_balance_wallet_outlined,
          keyboardType: TextInputType.number,
          validator: (value) {
            if (value == null || value.trim().isEmpty) {
              return 'Please enter household income (enter 0 if unemployed).';
            }
            return null;
          },
        ),
        const SizedBox(height: 28),

        // Section: Case Narrative
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                '3. Case Narrative & Officer Notes',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            TextButton.icon(
              icon: Icon(
                _isUrduText
                    ? Icons.check_circle_rounded
                    : Icons.translate_rounded,
                size: 16,
              ),
              label: Text(_isUrduText ? 'Urdu RTL Active' : 'Urdu/Roman Mode'),
              onPressed: () => setState(() => _isUrduText = !_isUrduText),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _descriptionController,
          maxLines: 4,
          textDirection: _isUrduText ? TextDirection.rtl : TextDirection.ltr,
          textAlign: _isUrduText ? TextAlign.right : TextAlign.left,
          decoration: InputDecoration(
            hintText: _isUrduText
                ? 'مستحق شہری کی تفصیلات اور وجوہات یہاں درج کریں...'
                : 'Record applicant\'s situation, family background, and immediate aid needed...',
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: appTheme.borderColor),
            ),
          ),
          validator: (value) {
            if (value == null || value.trim().length < 10) {
              return 'Please provide a descriptive explanation (min 10 characters).';
            }
            return null;
          },
        ),
        const SizedBox(height: 20),

        // Priority Quick Signals
        Text(
          'Quick Urgency Signals (Optional)',
          style: theme.textTheme.bodySmall?.copyWith(
            fontWeight: FontWeight.w700,
            color: theme.textTheme.bodySmall?.color,
          ),
        ),
        const SizedBox(height: 8),
        CheckboxListTile(
          value: _signalMedical,
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Medical Emergency (Life/health critical)'),
          onChanged: (val) => setState(() => _signalMedical = val ?? false),
        ),
        CheckboxListTile(
          value: _signalChildren,
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Children or Infants in Immediate Need'),
          onChanged: (val) => setState(() => _signalChildren = val ?? false),
        ),
        CheckboxListTile(
          value: _signalZeroIncome,
          contentPadding: EdgeInsets.zero,
          dense: true,
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text('Total Destitution (Zero Income / No earner)'),
          onChanged: (val) => setState(() => _signalZeroIncome = val ?? false),
        ),
      ],
    );
  }

  Widget _buildRawTextForm(
    BuildContext context,
    ThemeData theme,
    AppThemeExtension appTheme,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Verbatim Intake / Raw Audio Transcript',
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Paste a WhatsApp message, voice note transcription, or telephone notes. The Antigravity Intake Agent will normalize language (Urdu, Roman Urdu, English), extract applicant entities, and calculate priority scores.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.textTheme.bodySmall?.color?.withValues(alpha: 0.8),
          ),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: _rawTextController,
          maxLines: 8,
          decoration: InputDecoration(
            hintText:
                'Paste applicant\'s raw words, WhatsApp message, or telephone transcript here...\n\nExample:\n"Mera naam Asif hai, Korangi mein rehta hoon. 4 bachay hain aur ghar mein khanay ko kuch nahi hai..."',
            filled: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: appTheme.borderColor),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Optional Contact Overrides',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: AppTextField(
                controller: _nameController,
                label: 'Name (if known)',
                hintText: 'Optional override',
                prefixIcon: Icons.person_outline_rounded,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AppTextField(
                controller: _phoneController,
                label: 'Phone (if known)',
                hintText: 'Optional override',
                prefixIcon: Icons.phone_outlined,
                keyboardType: TextInputType.phone,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        AppTextField(
          controller: _locationController,
          label: 'Location (if known)',
          hintText: 'e.g. Lahore, Badami Bagh',
          prefixIcon: Icons.location_on_outlined,
        ),
        const SizedBox(height: 16),
        CrisisTypeCards(
          selected: _selectedCrisis,
          onSelected: (type) => setState(() => _selectedCrisis = type),
        ),
      ],
    );
  }
}
