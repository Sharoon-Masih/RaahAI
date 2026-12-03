import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_theme_extension.dart';
import '../../../core/widgets/animated_checkmark.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_snackbar.dart';
import '../../../core/widgets/app_text_field.dart';
import '../../../core/widgets/empty_state.dart';
import '../../../core/widgets/error_state.dart';
import '../../../core/widgets/skeleton_box.dart';
import '../application/submit_proof_controller.dart';
import '../data/models/volunteer_task_models.dart';

/// Callback type for picking proof images (enables clean testing without platform channels).
typedef ProofImagePickCallback = Future<({Uint8List bytes, String name})?> Function(
  ImageSource source,
);

/// Screen where a volunteer submits delivery completion note and proof photo/URL
/// (`POST /volunteer/tasks/{dispatch_id}/submit-completion`) at
/// `/volunteer/tasks/:dispatchId/submit`.
class SubmitProofScreen extends ConsumerStatefulWidget {
  const SubmitProofScreen({
    super.key,
    required this.dispatchId,
    this.imagePickerOverride,
  });

  final String dispatchId;
  final ProofImagePickCallback? imagePickerOverride;

  @override
  ConsumerState<SubmitProofScreen> createState() => _SubmitProofScreenState();
}

class _SubmitProofScreenState extends ConsumerState<SubmitProofScreen> {
  final _formKey = GlobalKey<FormState>();
  final _noteController = TextEditingController();
  final _proofUrlController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final state = ref.read(submitProofControllerProvider(widget.dispatchId));
      if (state.task == null && !state.isLoadingTask) {
        ref
            .read(submitProofControllerProvider(widget.dispatchId).notifier)
            .loadTask();
      }
    });
  }

  @override
  void dispose() {
    _noteController.dispose();
    _proofUrlController.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto(ImageSource source) async {
    try {
      Uint8List? bytes;
      String name = 'proof_photo.jpg';

      if (widget.imagePickerOverride != null) {
        final picked = await widget.imagePickerOverride!(source);
        if (picked == null) return;
        bytes = picked.bytes;
        name = picked.name;
      } else {
        final file = await _picker.pickImage(
          source: source,
          maxWidth: 1600,
          maxHeight: 1600,
          imageQuality: 85,
        );
        if (file == null) return;
        bytes = await file.readAsBytes();
        name = file.name.isNotEmpty ? file.name : 'proof_photo.jpg';
      }

      if (!mounted) return;
      await ref
          .read(submitProofControllerProvider(widget.dispatchId).notifier)
          .handlePickedImage(bytes: bytes, filename: name);

      if (!mounted) return;
      final updatedState =
          ref.read(submitProofControllerProvider(widget.dispatchId));
      if (updatedState.uploadedProofUrl != null &&
          updatedState.uploadedProofUrl!.isNotEmpty) {
        _proofUrlController.text = updatedState.uploadedProofUrl!;
      }
    } catch (e) {
      if (!mounted) return;
      AppSnackbar.show(
        context,
        message: 'Could not access photo: $e',
        type: AppSnackbarType.warning,
      );
    }
  }

  Future<void> _showReplaceSourceSheet() async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  leading: const Icon(Icons.camera_alt_outlined),
                  title: const Text('Take a new photo'),
                  onTap: () => Navigator.of(sheetCtx).pop(ImageSource.camera),
                ),
                ListTile(
                  leading: const Icon(Icons.photo_library_outlined),
                  title: const Text('Choose from gallery'),
                  onTap: () => Navigator.of(sheetCtx).pop(ImageSource.gallery),
                ),
              ],
            ),
          ),
        );
      },
    );
    if (source != null) {
      await _pickPhoto(source);
    }
  }

  Future<void> _handleSubmit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final controller = ref.read(
      submitProofControllerProvider(widget.dispatchId).notifier,
    );
    final updated = await controller.submit(
      deliveryNote: _noteController.text,
      manualProofUrl: _proofUrlController.text,
    );

    if (!mounted) return;

    if (updated != null) {
      await AnimatedSuccessDialog.show(
        context: context,
        title: 'Delivery Proof Submitted!',
        message: 'Proof has been submitted for Reception verification.',
        autoDismiss: const Duration(milliseconds: 1400),
      );
      if (mounted) {
        context.go(AppRoutes.volunteerTaskDetailPath(widget.dispatchId));
      }
    } else {
      final err =
          ref.read(submitProofControllerProvider(widget.dispatchId)).submitError;
      if (err != null) {
        AppSnackbar.show(
          context,
          message: err.message,
          type: AppSnackbarType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final state = ref.watch(submitProofControllerProvider(widget.dispatchId));
    final task = state.task;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          task != null && task.reopenReason?.trim().isNotEmpty == true
              ? 'Resubmit Delivery Proof'
              : 'Submit Delivery Proof',
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: _buildBody(context, theme, appTheme, state),
          ),
        ),
      ),
      bottomNavigationBar:
          (state.loadError != null && state.task == null) ||
                  state.isLoadingTask ||
                  state.task == null
              ? null
              : _buildBottomActionBar(context, theme, appTheme, state),
    );
  }

  Widget _buildBody(
    BuildContext context,
    ThemeData theme,
    AppThemeExtension appTheme,
    SubmitProofState state,
  ) {
    // 1. Loading task details
    if (state.isLoadingTask && state.task == null) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          SkeletonCard(height: 96),
          SizedBox(height: 12),
          SkeletonCard(height: 160),
          SizedBox(height: 12),
          SkeletonCard(height: 180),
        ],
      );
    }

    // 2. Error loading task
    if (state.loadError != null && state.task == null) {
      return ErrorState(
        message: state.loadError!.message,
        onRetry: () => ref
            .read(submitProofControllerProvider(widget.dispatchId).notifier)
            .loadTask(),
      );
    }

    final task = state.task;
    if (task == null) {
      return EmptyState(
        title: 'Task Not Found',
        message: 'This delivery task could not be found or has been completed.',
        icon: Icons.assignment_late_outlined,
        actionLabel: 'Back to Tasks',
        onActionPressed: () => context.go(AppRoutes.volunteerTasks),
      );
    }

    final hasReopen =
        task.reopenReason != null && task.reopenReason!.trim().isNotEmpty;

    return Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 108),
        children: [
          // Reopened reason reminder banner
          if (hasReopen) ...[
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: appTheme.statusObjectionRaised.withOpacity(0.10),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: appTheme.statusObjectionRaised.withOpacity(0.4),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.warning_amber_rounded,
                    color: appTheme.statusObjectionRaised,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Reception Reopen Reason',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: appTheme.statusObjectionRaised,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          task.reopenReason!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
          ],

          // Compact Task Summary Card
          _TaskHeaderCard(task: task),
          const SizedBox(height: 16),

          // Required Delivery Note
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: appTheme.borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Delivery Confirmation Note *',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Summarize what was delivered, who received it, and any important field observations.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _noteController,
                    label: 'Delivery note',
                    hintText:
                        'e.g., Delivered 2 food ration kits to Zainab Bibi at Lyari Sector 4.',
                    maxLines: 5,
                    enabled: !state.isSubmitting,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) {
                        return 'Delivery note is required';
                      }
                      if (trimmed.length < 3) {
                        return 'Please enter at least 3 characters';
                      }
                      if (trimmed.length > 2000) {
                        return 'Delivery note cannot exceed 2000 characters';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Proof Photo Card (Camera or Gallery + Preview + Replace + Progress)
          Card(
            elevation: 0,
            margin: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: appTheme.borderColor),
            ),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.photo_camera_outlined,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Delivery Proof Photo',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Capture a photo or pick one from your gallery so Reception can verify the delivery.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (!state.hasSelectedImage)
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            text: 'Camera',
                            icon: Icons.camera_alt_outlined,
                            variant: AppButtonVariant.tonal,
                            height: 46,
                            onPressed: state.isSubmitting
                                ? null
                                : () => _pickPhoto(ImageSource.camera),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppButton(
                            text: 'Gallery',
                            icon: Icons.photo_library_outlined,
                            variant: AppButtonVariant.secondary,
                            height: 46,
                            onPressed: state.isSubmitting
                                ? null
                                : () => _pickPhoto(ImageSource.gallery),
                          ),
                        ),
                      ],
                    )
                  else ...[
                    // Preview container with Replace / Remove controls
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: AspectRatio(
                        aspectRatio: 16 / 10,
                        child: Image.memory(
                          state.selectedImageBytes!,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Container(
                            color: theme.colorScheme.surfaceContainerHighest,
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.image_outlined,
                                  size: 32,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  state.selectedImageName ?? 'Selected photo',
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Upload Progress Bar
                    if (state.isUploading) ...[
                      LinearProgressIndicator(
                        value: state.uploadProgress > 0
                            ? state.uploadProgress
                            : null,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Uploading proof photo... ${(state.uploadProgress * 100).round()}%',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Upload Success Badge
                    if (!state.isUploading &&
                        state.uploadedProofUrl != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: appTheme.statusApproved.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.check_circle_outline_rounded,
                              size: 16,
                              color: appTheme.statusApproved,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Proof photo uploaded successfully.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: appTheme.statusApproved,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Upload Notice (Option C fallback when server endpoint not configured)
                    if (!state.isUploading && state.uploadNotice != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: appTheme.statusPendingReview.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.info_outline_rounded,
                              size: 16,
                              color: appTheme.statusPendingReview,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                state.uploadNotice!,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Upload Error Banner
                    if (!state.isUploading && state.uploadError != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color:
                              appTheme.statusObjectionRaised.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.error_outline_rounded,
                              size: 16,
                              color: appTheme.statusObjectionRaised,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Upload failed: ${state.uploadError!.message}',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: appTheme.statusObjectionRaised,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Replace & Remove Buttons
                    Row(
                      children: [
                        Expanded(
                          child: AppButton(
                            text: 'Replace photo',
                            icon: Icons.swap_horiz_rounded,
                            variant: AppButtonVariant.secondary,
                            height: 42,
                            onPressed: state.isUploading || state.isSubmitting
                                ? null
                                : _showReplaceSourceSheet,
                          ),
                        ),
                        const SizedBox(width: 10),
                        AppButton(
                          text: 'Remove',
                          icon: Icons.delete_outline_rounded,
                          variant: AppButtonVariant.ghost,
                          fullWidth: false,
                          height: 42,
                          onPressed: state.isUploading || state.isSubmitting
                              ? null
                              : () {
                                  ref
                                      .read(submitProofControllerProvider(
                                              widget.dispatchId)
                                          .notifier)
                                      .clearImage();
                                },
                        ),
                      ],
                    ),
                  ],

                  const Divider(height: 28),

                  // Proof URL input (Option A auto-fills here; Option C manual paste fallback)
                  AppTextField(
                    controller: _proofUrlController,
                    label: 'Proof Image URL (optional)',
                    hintText: 'https://example.com/proof-photo.jpg',
                    prefixIcon: Icons.link_rounded,
                    keyboardType: TextInputType.url,
                    enabled: !state.isSubmitting && !state.isUploading,
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.isEmpty) return null;
                      if (trimmed.length > 512) {
                        return 'URL cannot exceed 512 characters';
                      }
                      final uri = Uri.tryParse(trimmed);
                      if (uri == null ||
                          !(uri.scheme == 'http' || uri.scheme == 'https') ||
                          uri.host.isEmpty) {
                        return 'Enter a valid http:// or https:// image URL';
                      }
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionBar(
    BuildContext context,
    ThemeData theme,
    AppThemeExtension appTheme,
    SubmitProofState state,
  ) {
    final busy = state.isSubmitting || state.isUploading;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        border: Border(
          top: BorderSide(color: appTheme.borderColor),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: AppButton(
              text: 'Submit Delivery Proof',
              icon: Icons.verified_outlined,
              variant: AppButtonVariant.gradientPrimary,
              height: 52,
              isLoading: state.isSubmitting,
              onPressed: busy ? null : _handleSubmit,
            ),
          ),
        ),
      ),
    );
  }
}

class _TaskHeaderCard extends StatelessWidget {
  const _TaskHeaderCard({required this.task});

  final VolunteerTask task;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final displayTicket = task.ticketId.isNotEmpty
        ? task.ticketId
        : (task.dispatchId.length >= 8
            ? task.dispatchId.substring(0, 8)
            : task.dispatchId);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.45),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: appTheme.primarySoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.local_shipping_outlined,
              color: theme.colorScheme.primary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '#$displayTicket · ${task.applicantName ?? 'Applicant'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                if (task.location != null && task.location!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    task.location!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
