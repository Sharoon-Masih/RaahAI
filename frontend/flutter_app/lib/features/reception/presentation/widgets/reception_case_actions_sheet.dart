import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_theme_extension.dart';
import '../../../../core/widgets/app_button.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/skeleton_box.dart';
import '../../../applicant/data/models/application_enums.dart';
import '../../data/models/reception_models.dart';
import '../../data/models/volunteer_models.dart';
import '../../data/volunteers_repository.dart';

/// Available triage and workflow action types an officer can execute.
enum ReceptionActionType {
  approve,
  assignVolunteer,
  raiseObjection,
  reject,
  complete,
  reopen,
}

/// A comprehensive bottom sheet providing full action flows for a reception case:
/// - Approve Application
/// - Assign Volunteer (with live volunteer directory picker, auto-fill from AI recommendation, SMS draft)
/// - Raise Objection (with multi-select reasons and custom feedback)
/// - Reject Application (with justification)
/// - Complete Case (with completion/delivery notes)
/// - Reopen Case (with reason)
class ReceptionCaseActionsSheet extends ConsumerStatefulWidget {
  const ReceptionCaseActionsSheet({
    super.key,
    required this.detail,
    required this.initialAction,
    required this.onApprove,
    required this.onAssignVolunteer,
    required this.onRaiseObjection,
    required this.onReject,
    required this.onComplete,
    required this.onReopen,
  });

  final ReceptionCaseDetail detail;
  final ReceptionActionType initialAction;

  final Future<void> Function(
      {String? notes,
      String? volunteerId,
      String? volunteerInstruction,
      String? smsText}) onApprove;
  final Future<void> Function(
      {required String volunteerId,
      String? instruction,
      String? smsText}) onAssignVolunteer;
  final Future<void> Function(
      {required List<String> reasons, String? adminNotes}) onRaiseObjection;
  final Future<void> Function({required String reason, String? adminNotes})
      onReject;
  final Future<void> Function({String? completionNote}) onComplete;
  final Future<void> Function({required String reason}) onReopen;

  /// Helper to present this sheet nicely.
  static Future<void> show(
    BuildContext context, {
    required ReceptionCaseDetail detail,
    required ReceptionActionType initialAction,
    required Future<void> Function(
            {String? notes,
            String? volunteerId,
            String? volunteerInstruction,
            String? smsText})
        onApprove,
    required Future<void> Function(
            {required String volunteerId, String? instruction, String? smsText})
        onAssignVolunteer,
    required Future<void> Function(
            {required List<String> reasons, String? adminNotes})
        onRaiseObjection,
    required Future<void> Function({required String reason, String? adminNotes})
        onReject,
    required Future<void> Function({String? completionNote}) onComplete,
    required Future<void> Function({required String reason}) onReopen,
  }) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => ReceptionCaseActionsSheet(
        detail: detail,
        initialAction: initialAction,
        onApprove: onApprove,
        onAssignVolunteer: onAssignVolunteer,
        onRaiseObjection: onRaiseObjection,
        onReject: onReject,
        onComplete: onComplete,
        onReopen: onReopen,
      ),
    );
  }

  @override
  ConsumerState<ReceptionCaseActionsSheet> createState() =>
      _ReceptionCaseActionsSheetState();
}

class _ReceptionCaseActionsSheetState
    extends ConsumerState<ReceptionCaseActionsSheet> {
  late ReceptionActionType _currentAction;
  bool _isSubmitting = false;

  // Controllers for Approve / General
  final _adminNotesController = TextEditingController();

  // Controllers & state for Assign Volunteer
  final _volSearchController = TextEditingController();
  final _volunteerIdController = TextEditingController();
  final _volunteerInstructionController = TextEditingController();
  final _smsTextController = TextEditingController();
  Volunteer? _selectedVolunteer;
  List<Volunteer> _volunteersList = const [];
  bool _isLoadingVolunteers = false;

  // State for Raise Objection
  final Set<String> _selectedObjectionReasons = {};
  final List<String> _commonObjectionReasons = const [
    'Missing or invalid CNIC documentation',
    'Duplicate application in current cycle',
    'Reported address is outside operational coverage',
    'Inconsistent household income or family size',
    'Contact phone number unreachable',
    'Additional medical diagnosis documentation required',
  ];

  // Controllers for Reject
  final _rejectReasonController = TextEditingController();

  // Controllers for Complete
  final _completionNoteController = TextEditingController();

  // Controllers for Reopen
  final _reopenReasonController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _currentAction = widget.initialAction;
    _initializeFormDefaults();
  }

  void _initializeFormDefaults() {
    final ai = widget.detail.aiAssessment;

    // Prefill instructions and SMS from AI recommendations if available
    if (ai != null) {
      if (ai.recommendedActionPlan != null &&
          ai.recommendedActionPlan!.isNotEmpty) {
        _volunteerInstructionController.text = ai.recommendedActionPlan!;
      }
      if (ai.suggestedSmsDraft != null && ai.suggestedSmsDraft!.isNotEmpty) {
        _smsTextController.text = ai.suggestedSmsDraft!;
      }
      if (ai.recommendedVolunteerId != null &&
          ai.recommendedVolunteerId!.isNotEmpty) {
        _volunteerIdController.text = ai.recommendedVolunteerId!;
      }
    }

    if (_currentAction == ReceptionActionType.assignVolunteer ||
        _currentAction == ReceptionActionType.approve) {
      _loadVolunteers();
    }
  }

  Future<void> _loadVolunteers({String? search}) async {
    setState(() => _isLoadingVolunteers = true);
    try {
      final repo = ref.read(volunteersRepositoryProvider);
      final res = await repo.listVolunteers(
        search: search,
        limit: 15,
        available: true,
      );
      if (mounted) {
        setState(() {
          _volunteersList = res.data;
          _isLoadingVolunteers = false;

          // If prefilled volunteer ID matches, select it
          if (_volunteerIdController.text.isNotEmpty &&
              _selectedVolunteer == null) {
            final match = _volunteersList
                .where((v) => v.id == _volunteerIdController.text)
                .firstOrNull;
            if (match != null) {
              _selectedVolunteer = match;
            }
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingVolunteers = false);
      }
    }
  }

  @override
  void dispose() {
    _adminNotesController.dispose();
    _volSearchController.dispose();
    _volunteerIdController.dispose();
    _volunteerInstructionController.dispose();
    _smsTextController.dispose();
    _rejectReasonController.dispose();
    _completionNoteController.dispose();
    _reopenReasonController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    if (_isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      switch (_currentAction) {
        case ReceptionActionType.approve:
          await widget.onApprove(
            notes: _adminNotesController.text.trim(),
            volunteerId: _selectedVolunteer?.id ??
                (_volunteerIdController.text.trim().isNotEmpty
                    ? _volunteerIdController.text.trim()
                    : null),
            volunteerInstruction:
                _volunteerInstructionController.text.trim().isNotEmpty
                    ? _volunteerInstructionController.text.trim()
                    : null,
            smsText: _smsTextController.text.trim().isNotEmpty
                ? _smsTextController.text.trim()
                : null,
          );
          break;

        case ReceptionActionType.assignVolunteer:
          final volId =
              _selectedVolunteer?.id ?? _volunteerIdController.text.trim();
          if (volId.isEmpty) {
            AppSnackbar.show(
              context,
              message: 'Please select or enter a Volunteer ID',
              type: AppSnackbarType.warning,
            );
            setState(() => _isSubmitting = false);
            return;
          }
          await widget.onAssignVolunteer(
            volunteerId: volId,
            instruction: _volunteerInstructionController.text.trim().isNotEmpty
                ? _volunteerInstructionController.text.trim()
                : null,
            smsText: _smsTextController.text.trim().isNotEmpty
                ? _smsTextController.text.trim()
                : null,
          );
          break;

        case ReceptionActionType.raiseObjection:
          if (_selectedObjectionReasons.isEmpty &&
              _adminNotesController.text.trim().isEmpty) {
            AppSnackbar.show(
              context,
              message:
                  'Select at least one objection reason or provide an explanation',
              type: AppSnackbarType.warning,
            );
            setState(() => _isSubmitting = false);
            return;
          }
          final reasons = _selectedObjectionReasons.isEmpty
              ? [_adminNotesController.text.trim()]
              : _selectedObjectionReasons.toList();
          await widget.onRaiseObjection(
            reasons: reasons,
            adminNotes: _adminNotesController.text.trim().isNotEmpty
                ? _adminNotesController.text.trim()
                : null,
          );
          break;

        case ReceptionActionType.reject:
          final reason = _rejectReasonController.text.trim();
          if (reason.isEmpty) {
            AppSnackbar.show(
              context,
              message: 'Rejection reason is required',
              type: AppSnackbarType.warning,
            );
            setState(() => _isSubmitting = false);
            return;
          }
          await widget.onReject(
            reason: reason,
            adminNotes: _adminNotesController.text.trim().isNotEmpty
                ? _adminNotesController.text.trim()
                : null,
          );
          break;

        case ReceptionActionType.complete:
          await widget.onComplete(
            completionNote: _completionNoteController.text.trim().isNotEmpty
                ? _completionNoteController.text.trim()
                : null,
          );
          break;

        case ReceptionActionType.reopen:
          final reason = _reopenReasonController.text.trim();
          if (reason.isEmpty) {
            AppSnackbar.show(
              context,
              message: 'Reason is required to reopen the case',
              type: AppSnackbarType.warning,
            );
            setState(() => _isSubmitting = false);
            return;
          }
          await widget.onReopen(reason: reason);
          break;
      }

      if (mounted) {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isSubmitting = false);
        AppSnackbar.show(
          context,
          message: 'Action failed: $e',
          type: AppSnackbarType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: appTheme.elevatedShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.only(bottom: bottomInset),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    margin: const EdgeInsets.symmetric(vertical: 12),
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.dividerColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),

                // Header Bar
                _buildHeader(context),

                // Action Switcher Tabs
                _buildActionTabs(context),

                const Divider(height: 1),

                // Action-specific form content
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(20),
                    child: _buildCurrentActionForm(context),
                  ),
                ),

                const Divider(height: 1),

                // Bottom Confirmation Button
                _buildFooterActions(context),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 16, 12),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.gavel_rounded,
              color: theme.colorScheme.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Case Action: ${widget.detail.ticketId}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  widget.detail.summary.applicantName ?? 'Applicant',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.textTheme.bodySmall?.color?.withOpacity(0.7),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close_rounded),
            tooltip: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }

  Widget _buildActionTabs(BuildContext context) {
    final currentStatus = widget.detail.workflowStatus;

    // Filter available actions according to current workflow state
    final allowedActions = <ReceptionActionType>[];
    if (currentStatus == WorkflowStatus.pendingReview ||
        currentStatus == WorkflowStatus.objectionRaised) {
      allowedActions.addAll([
        ReceptionActionType.approve,
        ReceptionActionType.assignVolunteer,
        ReceptionActionType.raiseObjection,
        ReceptionActionType.reject,
      ]);
    } else if (currentStatus == WorkflowStatus.approved) {
      allowedActions.addAll([
        ReceptionActionType.assignVolunteer,
        ReceptionActionType.complete,
        ReceptionActionType.reject,
      ]);
    } else if (currentStatus == WorkflowStatus.assigned ||
        currentStatus == WorkflowStatus.inProgress ||
        currentStatus == WorkflowStatus.deliverySubmitted) {
      allowedActions.addAll([
        ReceptionActionType.complete,
        ReceptionActionType.assignVolunteer,
        ReceptionActionType.reopen,
      ]);
    } else {
      allowedActions.addAll([
        ReceptionActionType.reopen,
      ]);
    }

    if (!allowedActions.contains(_currentAction) && allowedActions.isNotEmpty) {
      _currentAction = allowedActions.first;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: allowedActions.map((action) {
          final isSelected = _currentAction == action;
          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              selected: isSelected,
              label: Text(_actionTitle(action)),
              avatar: Icon(_actionIcon(action), size: 16),
              onSelected: (selected) {
                if (selected) {
                  setState(() {
                    _currentAction = action;
                    if (action == ReceptionActionType.assignVolunteer &&
                        _volunteersList.isEmpty) {
                      _loadVolunteers();
                    }
                  });
                }
              },
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildCurrentActionForm(BuildContext context) {
    switch (_currentAction) {
      case ReceptionActionType.approve:
        return _buildApproveForm(context);
      case ReceptionActionType.assignVolunteer:
        return _buildAssignVolunteerForm(context);
      case ReceptionActionType.raiseObjection:
        return _buildRaiseObjectionForm(context);
      case ReceptionActionType.reject:
        return _buildRejectForm(context);
      case ReceptionActionType.complete:
        return _buildCompleteForm(context);
      case ReceptionActionType.reopen:
        return _buildReopenForm(context);
    }
  }

  // --- APPROVE FORM ---
  Widget _buildApproveForm(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              const Icon(Icons.check_circle_outline_rounded,
                  color: Colors.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Approving this case marks it as verified and readies it for field resource allocation and dispatch.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.green.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        TextField(
          controller: _adminNotesController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Administrative Approval Notes (optional)',
            hintText:
                'e.g. Phone verification conducted with applicant; eligibility criteria confirmed.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),

        // Optional quick volunteer assignment on approval
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text(
            'Assign Volunteer Now (Optional)',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
          ),
          subtitle: const Text(
            'Dispatch immediately upon approval',
            style: TextStyle(fontSize: 12),
          ),
          children: [
            _buildVolunteerPicker(context),
          ],
        ),
      ],
    );
  }

  // --- ASSIGN VOLUNTEER FORM ---
  Widget _buildAssignVolunteerForm(BuildContext context) {
    final theme = Theme.of(context);
    final ai = widget.detail.aiAssessment;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (ai?.recommendedVolunteerProfile != null ||
            ai?.recommendedActionPlan != null) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.indigo.withOpacity(0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.indigo.withOpacity(0.2)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.auto_awesome_rounded,
                        size: 16, color: Colors.indigo),
                    SizedBox(width: 6),
                    Text(
                      'AI Dispatch Recommendation',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: Colors.indigo,
                      ),
                    ),
                  ],
                ),
                if (ai?.recommendedVolunteerProfile != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Profile: ${ai!.recommendedVolunteerProfile}',
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                ],
                if (ai?.recommendedResource != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Resource: ${ai!.recommendedResource}',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],

        // Volunteer Directory Picker
        Text(
          'Select Volunteer',
          style:
              theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        _buildVolunteerPicker(context),
        const SizedBox(height: 16),

        // Volunteer Instructions
        TextField(
          controller: _volunteerInstructionController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Field Delivery Instructions',
            hintText:
                'e.g. Deliver Ration Pack B to 2nd Floor, Street 4. Verify CNIC copy upon handoff.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),

        // Volunteer SMS Draft
        TextField(
          controller: _smsTextController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'SMS Notification to Volunteer (optional)',
            hintText:
                'e.g. RaahAI: Case #123 assigned to you. Location: Orangi Town. Please check app.',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildVolunteerPicker(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Search bar
        TextField(
          controller: _volSearchController,
          decoration: InputDecoration(
            hintText: 'Search active volunteers by name or city...',
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _volSearchController.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    onPressed: () {
                      _volSearchController.clear();
                      _loadVolunteers();
                    },
                  )
                : null,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
          onSubmitted: (val) => _loadVolunteers(search: val.trim()),
        ),
        const SizedBox(height: 10),

        if (_isLoadingVolunteers) ...[
          const SkeletonBox(height: 50),
          const SizedBox(height: 6),
          const SkeletonBox(height: 50),
        ] else if (_volunteersList.isEmpty) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.4),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Text(
                'No available volunteers found. You can enter a Volunteer UUID manually below.',
                style: TextStyle(fontSize: 12),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ] else ...[
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            decoration: BoxDecoration(
              border: Border.all(color: appTheme.borderColor),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _volunteersList.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (ctx, idx) {
                  final vol = _volunteersList[idx];
                  final isSelected = _selectedVolunteer?.id == vol.id;

                  return ListTile(
                    dense: true,
                    selected: isSelected,
                    selectedTileColor:
                        theme.colorScheme.primary.withOpacity(0.08),
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor:
                          theme.colorScheme.primary.withOpacity(0.12),
                      child: Text(
                        vol.fullName.isNotEmpty
                            ? vol.fullName[0].toUpperCase()
                            : 'V',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ),
                    title: Text(
                      vol.fullName,
                      style: const TextStyle(
                          fontWeight: FontWeight.w700, fontSize: 13),
                    ),
                    subtitle: Text(
                      '${vol.city} ${vol.area != null ? "• ${vol.area}" : ""} • Active cases: ${vol.activeAssignmentsCount}',
                      style: const TextStyle(fontSize: 11),
                    ),
                    trailing: isSelected
                        ? Icon(Icons.check_circle_rounded,
                            color: theme.colorScheme.primary, size: 20)
                        : null,
                    onTap: () {
                      setState(() {
                        _selectedVolunteer = vol;
                        _volunteerIdController.text = vol.id;
                      });
                    },
                  );
                },
              ),
            ),
          ),
        ],
        const SizedBox(height: 10),

        // Manual ID input fallback
        TextField(
          controller: _volunteerIdController,
          decoration: InputDecoration(
            labelText: 'Volunteer UUID',
            hintText: 'Enter volunteer ID manually',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          ),
        ),
      ],
    );
  }

  // --- RAISE OBJECTION FORM ---
  Widget _buildRaiseObjectionForm(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.orange.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.orange.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.orange),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Raising an objection pauses the case and sends feedback to the applicant to correct their information and resubmit.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.brown.shade800,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Select Specific Objections / Deficiencies:',
          style: theme.textTheme.labelMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        ..._commonObjectionReasons.map((reason) {
          final isChecked = _selectedObjectionReasons.contains(reason);
          return CheckboxListTile(
            dense: true,
            value: isChecked,
            contentPadding: EdgeInsets.zero,
            title: Text(reason, style: const TextStyle(fontSize: 13)),
            onChanged: (val) {
              setState(() {
                if (val == true) {
                  _selectedObjectionReasons.add(reason);
                } else {
                  _selectedObjectionReasons.remove(reason);
                }
              });
            },
          );
        }),
        const SizedBox(height: 14),
        TextField(
          controller: _adminNotesController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Additional Instructions for Applicant',
            hintText:
                'Describe clearly what document or information is needed for resubmission...',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  // --- REJECT FORM ---
  Widget _buildRejectForm(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.red.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.red.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              const Icon(Icons.cancel_outlined, color: Colors.red),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Rejecting permanently closes this request under this ticket ID. A clear reason must be documented.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.red.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _rejectReasonController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Applicant-Facing Rejection Reason *',
            hintText:
                'e.g. Household income exceeds the humanitarian threshold for emergency cash grant.',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _adminNotesController,
          maxLines: 2,
          decoration: const InputDecoration(
            labelText: 'Internal Committee Notes (optional)',
            hintText: 'Audit notes recorded for internal review logs...',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  // --- COMPLETE FORM ---
  Widget _buildCompleteForm(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.green.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.green.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              const Icon(Icons.task_alt_rounded, color: Colors.green),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Mark this humanitarian assistance cycle as fully delivered and verified.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.green.shade900,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _completionNoteController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Delivery Verification & Completion Note',
            hintText:
                'e.g. Aid delivered by volunteer Ali. Signed delivery voucher confirmed and filed in audit archive.',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  // --- REOPEN FORM ---
  Widget _buildReopenForm(BuildContext context) {
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.amber.withOpacity(0.1),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.amber.withOpacity(0.3)),
          ),
          child: Row(
            children: [
              const Icon(Icons.replay_rounded, color: Colors.amber),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Reopening moves the case back into active review/assignment for re-triage or reassignment.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.brown.shade800,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _reopenReasonController,
          maxLines: 3,
          decoration: const InputDecoration(
            labelText: 'Reason for Reopening Case *',
            hintText:
                'e.g. Volunteer reported applicant shifted address; re-routing to local district volunteer.',
            border: OutlineInputBorder(),
          ),
        ),
      ],
    );
  }

  Widget _buildFooterActions(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              onPressed:
                  _isSubmitting ? null : () => Navigator.of(context).pop(),
              child: const Text('Cancel'),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 2,
            child: AppButton(
              text: _actionButtonLabel(_currentAction),
              icon: _actionIcon(_currentAction),
              variant: _actionVariant(_currentAction),
              isLoading: _isSubmitting,
              onPressed: _handleSubmit,
            ),
          ),
        ],
      ),
    );
  }

  String _actionTitle(ReceptionActionType action) {
    switch (action) {
      case ReceptionActionType.approve:
        return 'Approve';
      case ReceptionActionType.assignVolunteer:
        return 'Assign Volunteer';
      case ReceptionActionType.raiseObjection:
        return 'Raise Objection';
      case ReceptionActionType.reject:
        return 'Reject';
      case ReceptionActionType.complete:
        return 'Mark Complete';
      case ReceptionActionType.reopen:
        return 'Reopen';
    }
  }

  String _actionButtonLabel(ReceptionActionType action) {
    switch (action) {
      case ReceptionActionType.approve:
        return 'Confirm Approval';
      case ReceptionActionType.assignVolunteer:
        return 'Assign & Dispatch';
      case ReceptionActionType.raiseObjection:
        return 'Submit Objection';
      case ReceptionActionType.reject:
        return 'Confirm Rejection';
      case ReceptionActionType.complete:
        return 'Verify & Complete';
      case ReceptionActionType.reopen:
        return 'Reopen Case';
    }
  }

  IconData _actionIcon(ReceptionActionType action) {
    switch (action) {
      case ReceptionActionType.approve:
        return Icons.check_circle_rounded;
      case ReceptionActionType.assignVolunteer:
        return Icons.person_add_alt_1_rounded;
      case ReceptionActionType.raiseObjection:
        return Icons.warning_amber_rounded;
      case ReceptionActionType.reject:
        return Icons.cancel_rounded;
      case ReceptionActionType.complete:
        return Icons.task_alt_rounded;
      case ReceptionActionType.reopen:
        return Icons.replay_rounded;
    }
  }

  AppButtonVariant _actionVariant(ReceptionActionType action) {
    switch (action) {
      case ReceptionActionType.approve:
      case ReceptionActionType.assignVolunteer:
      case ReceptionActionType.complete:
        return AppButtonVariant.gradientPrimary;
      case ReceptionActionType.raiseObjection:
      case ReceptionActionType.reopen:
        return AppButtonVariant.tonal;
      case ReceptionActionType.reject:
        return AppButtonVariant.danger;
    }
  }
}
