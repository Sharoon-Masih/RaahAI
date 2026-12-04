import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/theme/app_theme_extension.dart';
import 'package:raahai/core/widgets/app_snackbar.dart';
import 'package:raahai/core/widgets/app_text_field.dart';
import 'package:raahai/core/widgets/avatar.dart';
import 'package:raahai/core/widgets/confirm_dialog.dart';
import 'package:raahai/core/widgets/empty_state.dart';
import 'package:raahai/core/widgets/error_state.dart';
import 'package:raahai/core/widgets/phone_link.dart';
import 'package:raahai/core/widgets/skeleton_box.dart';
import 'package:raahai/features/reception/application/volunteer_detail_controller.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';

/// Detailed profile dossier and management screen for a field volunteer.
class VolunteerDetailScreen extends ConsumerStatefulWidget {
  const VolunteerDetailScreen({
    super.key,
    required this.volunteerId,
  });

  final String volunteerId;

  @override
  ConsumerState<VolunteerDetailScreen> createState() =>
      _VolunteerDetailScreenState();
}

class _VolunteerDetailScreenState
    extends ConsumerState<VolunteerDetailScreen> {
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final state = ref.watch(volunteerDetailControllerProvider(widget.volunteerId));
    final controller =
        ref.read(volunteerDetailControllerProvider(widget.volunteerId).notifier);

    // Listen for action messages or errors
    ref.listen(
      volunteerDetailControllerProvider(widget.volunteerId),
      (prev, next) {
        if (next.actionMessage != null &&
            next.actionMessage != prev?.actionMessage) {
          AppSnackbar.show(
            context,
            message: next.actionMessage!,
            type: AppSnackbarType.success,
          );
          controller.clearMessages();
        } else if (next.errorMessage != null &&
            next.errorMessage != prev?.errorMessage) {
          AppSnackbar.show(
            context,
            message: next.errorMessage!,
            type: AppSnackbarType.error,
          );
          controller.clearMessages();
        }
      },
    );

    final volunteer = state.volunteer;

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: Text(
          volunteer != null ? volunteer.fullName : 'Volunteer Profile',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: state.isLoading ? null : () => controller.load(),
          ),
          if (volunteer != null) ...[
            IconButton(
              tooltip: 'Edit Profile',
              icon: const Icon(Icons.edit_outlined),
              onPressed: state.isActionLoading
                  ? null
                  : () => _showEditDialog(context, volunteer),
            ),
            IconButton(
              tooltip: 'Deactivate Volunteer',
              icon: Icon(Icons.delete_outline_rounded,
                  color: appTheme.statusObjectionRaised),
              onPressed: state.isActionLoading
                  ? null
                  : () => _handleDelete(volunteer),
            ),
          ],
        ],
      ),
      body: state.isLoading && volunteer == null
          ? _buildLoadingSkeleton()
          : state.errorMessage != null && volunteer == null
              ? ErrorState(
                  message: state.errorMessage!,
                  onRetry: () => controller.load(),
                )
              : volunteer == null
                  ? EmptyState(
                      title: 'Volunteer Not Found',
                      message:
                          'This volunteer record does not exist or has been removed.',
                      icon: Icons.person_off_rounded,
                      actionLabel: 'Go Back',
                      onActionPressed: () => context.pop(),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 24,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 800),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _buildHeroCard(context, volunteer, state),
                              const SizedBox(height: 20),
                              _buildWorkloadCard(context, volunteer),
                              const SizedBox(height: 20),
                              _buildContactCard(context, volunteer),
                              const SizedBox(height: 20),
                              _buildSkillsCard(context, volunteer),
                              const SizedBox(height: 20),
                              _buildAccountCard(context, volunteer, state),
                              const SizedBox(height: 32),
                            ],
                          ),
                        ),
                      ),
                    ),
    );
  }

  Widget _buildHeroCard(
    BuildContext context,
    Volunteer volunteer,
    VolunteerDetailState state,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final controller =
        ref.read(volunteerDetailControllerProvider(widget.volunteerId).notifier);

    final statusBg = volunteer.isAvailable
        ? appTheme.statusApproved.withOpacity(0.12)
        : appTheme.statusPendingReview.withOpacity(0.12);
    final statusColor = volunteer.isAvailable
        ? appTheme.statusApproved
        : appTheme.statusPendingReview;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: appTheme.borderColor),
        boxShadow: appTheme.cardShadow,
      ),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Hero(
                tag: 'volunteer-avatar-${volunteer.id}',
                child: Avatar(name: volunteer.fullName, radius: 32),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      volunteer.fullName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Icon(
                          Icons.location_on_outlined,
                          size: 15,
                          color: theme.colorScheme.onSurface.withOpacity(0.6),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          volunteer.area != null && volunteer.area!.isNotEmpty
                              ? '${volunteer.city} • ${volunteer.area}'
                              : volunteer.city,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withOpacity(0.7),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: statusBg,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: statusColor.withOpacity(0.35),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                volunteer.isAvailable
                                    ? 'Available Now'
                                    : 'On Assignment / Busy',
                                style: TextStyle(
                                  color: statusColor,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (volunteer.hasLoginAccount)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: appTheme.statusApproved.withOpacity(0.08),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: appTheme.statusApproved.withOpacity(0.3),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.smartphone_rounded,
                                  size: 13,
                                  color: appTheme.statusApproved,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'App Access Enabled',
                                  style: TextStyle(
                                    color: appTheme.statusApproved,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 28),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Duty Status:',
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                icon: state.isActionLoading
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        volunteer.isAvailable
                            ? Icons.pause_circle_outline_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 18,
                      ),
                label: Text(
                  volunteer.isAvailable
                      ? 'Set as Unavailable'
                      : 'Set as Available',
                ),
                onPressed: state.isActionLoading
                    ? null
                    : () => controller.toggleAvailability(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildWorkloadCard(BuildContext context, Volunteer volunteer) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    final hasActive = volunteer.activeAssignmentsCount > 0;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.assignment_outlined,
                  size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Current Field Missions & Workload',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: hasActive
                      ? appTheme.statusPendingReview.withOpacity(0.12)
                      : appTheme.statusApproved.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Text(
                      '${volunteer.activeAssignmentsCount}',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: hasActive
                            ? appTheme.statusPendingReview
                            : appTheme.statusApproved,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Active Cases',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.onSurface.withOpacity(0.7),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Text(
                  hasActive
                      ? 'Volunteer is actively assigned to ${volunteer.activeAssignmentsCount} case mission(s). Case dispatches are managed via the Reception Case Queue.'
                      : 'Volunteer has zero active assignments and is fully ready for urgent aid dispatches.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.8),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildContactCard(BuildContext context, Volunteer volunteer) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    final createdDateStr = volunteer.createdAt != null
        ? DateFormat('MMMM d, yyyy').format(volunteer.createdAt!)
        : 'Unknown';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.contact_phone_outlined,
                  size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Contact Information',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Phone Number:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
              ),
              PhoneLink(phoneNumber: volunteer.phone, showWhatsApp: true),
            ],
          ),
          if (volunteer.email != null && volunteer.email!.isNotEmpty) ...[
            const Divider(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Email Address:',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurface.withOpacity(0.65),
                  ),
                ),
                SelectableText(
                  volunteer.email!,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
          const Divider(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Registered Since:',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withOpacity(0.65),
                ),
              ),
              Text(
                createdDateStr,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSkillsCard(BuildContext context, Volunteer volunteer) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.military_tech_outlined,
                  size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Skills & Relief Capabilities',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (volunteer.skills.isEmpty)
            Text(
              'No specialized capabilities tagged yet.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withOpacity(0.6),
                fontStyle: FontStyle.italic,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: volunteer.skills.map((skill) {
                return Chip(
                  label: Text(skill),
                  backgroundColor: theme.colorScheme.primaryContainer.withOpacity(0.6),
                  side: BorderSide(
                    color: theme.colorScheme.primary.withOpacity(0.2),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildAccountCard(
    BuildContext context,
    Volunteer volunteer,
    VolunteerDetailState state,
  ) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.security_rounded,
                  size: 20, color: theme.colorScheme.primary),
              const SizedBox(width: 8),
              Text(
                'Mobile App Access & Credentials',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (volunteer.hasLoginAccount) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: appTheme.statusApproved.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: appTheme.statusApproved.withOpacity(0.25),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.check_circle_outline_rounded,
                    color: appTheme.statusApproved,
                    size: 24,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Active Volunteer Account',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: appTheme.statusApproved,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'User ID: ${volunteer.userId}',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withOpacity(0.7),
                            fontFamily: 'monospace',
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ] else ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: appTheme.statusPendingReview.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: appTheme.statusPendingReview.withOpacity(0.25),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: appTheme.statusPendingReview,
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'No Mobile Login Account',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          color: appTheme.statusPendingReview,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'This volunteer is registered in the directory but does not yet have credentials to sign into the RaahAI Volunteer app.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.75),
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton.icon(
                    icon: const Icon(Icons.key_rounded, size: 16),
                    label: const Text('Provision Login Account'),
                    onPressed: state.isActionLoading
                        ? null
                        : () => _showProvisionAccountDialog(context),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _showProvisionAccountDialog(BuildContext context) {
    final passwordController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Provision App Account'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Set a temporary password for this volunteer to log in with their phone number.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 16),
                AppTextField(
                  controller: passwordController,
                  label: 'Password *',
                  hintText: 'Minimum 6 characters',
                  prefixIcon: Icons.lock_outline_rounded,
                  isPassword: true,
                  validator: (v) {
                    if (v == null || v.trim().length < 6) {
                      return 'Password must be at least 6 characters';
                    }
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final pwd = passwordController.text.trim();
                  Navigator.of(ctx).pop();
                  final controller = ref.read(
                    volunteerDetailControllerProvider(widget.volunteerId).notifier,
                  );
                  await controller.createAccount(pwd);
                }
              },
              child: const Text('Create Account'),
            ),
          ],
        );
      },
    );
  }

  void _showEditDialog(BuildContext context, Volunteer volunteer) {
    final nameController = TextEditingController(text: volunteer.fullName);
    final phoneController = TextEditingController(text: volunteer.phone);
    final emailController = TextEditingController(text: volunteer.email ?? '');
    final cityController = TextEditingController(text: volunteer.city);
    final areaController = TextEditingController(text: volunteer.area ?? '');
    final formKey = GlobalKey<FormState>();

    showDialog<void>(
      context: context,
      builder: (ctx) {
        return AlertDialog(
          title: const Text('Edit Volunteer Profile'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AppTextField(
                      controller: nameController,
                      label: 'Full Name *',
                      validator: (v) =>
                          v == null || v.trim().length < 2 ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: phoneController,
                      label: 'Phone *',
                      validator: (v) =>
                          v == null || v.trim().length < 7 ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: emailController,
                      label: 'Email',
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: cityController,
                      label: 'City *',
                      validator: (v) =>
                          v == null || v.trim().isEmpty ? 'Required' : null,
                    ),
                    const SizedBox(height: 12),
                    AppTextField(
                      controller: areaController,
                      label: 'Area / Sector',
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(0, 48)),
              onPressed: () async {
                if (formKey.currentState!.validate()) {
                  final input = UpdateVolunteerInput(
                    fullName: nameController.text.trim(),
                    phone: phoneController.text.trim(),
                    email: emailController.text.trim().isNotEmpty
                        ? emailController.text.trim()
                        : null,
                    city: cityController.text.trim(),
                    area: areaController.text.trim().isNotEmpty
                        ? areaController.text.trim()
                        : null,
                  );
                  Navigator.of(ctx).pop();
                  final controller = ref.read(
                    volunteerDetailControllerProvider(widget.volunteerId).notifier,
                  );
                  await controller.updateProfile(input);
                }
              },
              child: const Text('Save Changes'),
            ),
          ],
        );
      },
    );
  }

  Future<void> _handleDelete(Volunteer volunteer) async {
    if (volunteer.activeAssignmentsCount > 0) {
      AppSnackbar.show(
        context,
        message:
            'Cannot deactivate volunteer with ${volunteer.activeAssignmentsCount} active field mission(s). Reassign cases first.',
        type: AppSnackbarType.warning,
      );
      return;
    }

    final confirmed = await ConfirmDialog.show(
      context,
      title: 'Deactivate Volunteer',
      content:
          'Are you sure you want to remove "${volunteer.fullName}" from the field volunteer registry?',
      confirmLabel: 'Deactivate',
      isDanger: true,
    );

    if (confirmed != true || !mounted) return;

    final controller = ref.read(
      volunteerDetailControllerProvider(widget.volunteerId).notifier,
    );
    final success = await controller.deleteVolunteer();
    if (!mounted) return;
    if (success) {
      AppSnackbar.show(
        context,
        message: 'Volunteer deactivated successfully.',
        type: AppSnackbarType.success,
      );
      context.go(AppRoutes.receptionVolunteers);
    }
  }

  Widget _buildLoadingSkeleton() {
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: const Column(
            children: [
              SkeletonBox(height: 160, width: double.infinity, borderRadius: 20),
              SizedBox(height: 20),
              SkeletonBox(height: 100, width: double.infinity, borderRadius: 16),
              SizedBox(height: 20),
              SkeletonBox(height: 140, width: double.infinity, borderRadius: 16),
              SizedBox(height: 20),
              SkeletonBox(height: 90, width: double.infinity, borderRadius: 16),
            ],
          ),
        ),
      ),
    );
  }
}
