import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/theme_mode_controller.dart';
import '../../core/widgets/action_bottom_sheet.dart';
import '../../core/widgets/ai_card.dart';
import '../../core/widgets/app_button.dart';
import '../../core/widgets/app_dropdown.dart';
import '../../core/widgets/app_snackbar.dart';
import '../../core/widgets/app_text_field.dart';
import '../../core/widgets/avatar.dart';
import '../../core/widgets/case_card.dart';
import '../../core/widgets/confirm_dialog.dart';
import '../../core/widgets/connectivity_banner.dart';
import '../../core/widgets/empty_state.dart';
import '../../core/widgets/error_state.dart';
import '../../core/widgets/filter_chips_bar.dart';
import '../../core/widgets/notification_bell.dart';
import '../../core/widgets/phone_link.dart';
import '../../core/widgets/search_bar_field.dart';
import '../../core/widgets/section_header.dart';
import '../../core/widgets/severity_badge.dart';
import '../../core/widgets/skeleton_box.dart';
import '../../core/widgets/stat_tile.dart';
import '../../core/widgets/status_chip.dart';
import '../../core/widgets/step_indicator.dart';
import '../../core/widgets/timeline_view.dart';
import '../../core/widgets/volunteer_tile.dart';

/// Debug-only Component Gallery showcasing all RaahAI shared components
/// in all four states (Loading, Empty, Error, Success) across Light & Dark themes.
class GalleryScreen extends ConsumerStatefulWidget {
  const GalleryScreen({super.key});

  @override
  ConsumerState<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends ConsumerState<GalleryScreen> {
  String _selectedFilter = 'All';
  String? _dropdownValue = 'food';
  int _currentStep = 1;
  bool _showOfflineBanner = false;
  String _currentGalleryTab = 'All Components';

  static const List<String> _statuses = [
    'SUBMITTED',
    'AI_PROCESSING',
    'PENDING_REVIEW',
    'OBJECTION_RAISED',
    'APPROVED',
    'ASSIGNED',
    'IN_PROGRESS',
    'DELIVERY_SUBMITTED',
    'COMPLETED',
    'REJECTED',
    'AI_FAILED',
  ];

  static const List<String> _severities = [
    'LOW',
    'MEDIUM',
    'HIGH',
    'CRITICAL',
  ];

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Design System & Component Gallery'),
        actions: [
          NotificationBell(
            unreadCount: 4,
            onPressed: () {
              AppSnackbar.showInfo(context, 'Notification bell clicked');
            },
          ),
          IconButton(
            icon: Icon(
              themeMode == ThemeMode.dark
                  ? Icons.light_mode_rounded
                  : Icons.dark_mode_rounded,
            ),
            tooltip: 'Toggle Theme',
            onPressed: () {
              ref.read(themeModeProvider.notifier).setThemeMode(
                    themeMode == ThemeMode.dark
                        ? ThemeMode.light
                        : ThemeMode.dark,
                  );
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          ConnectivityBanner(
            isOffline: _showOfflineBanner,
            message: 'No internet connection. Retrying automatically...',
          ),
          // Category tabs
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: FilterChipsBar<String>(
              options: const [
                'All Components',
                'States (4 Views)',
                'Buttons & Inputs',
                'Status & Severity',
                'Cards & Tiles',
                'Dialogs & Sheets',
              ],
              selectedOption: _currentGalleryTab,
              onSelected: (opt) => setState(() => _currentGalleryTab = opt),
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_currentGalleryTab == 'All Components' ||
                    _currentGalleryTab == 'States (4 Views)') ...[
                  const SectionHeader(
                    title: 'Four Core States',
                    subtitle: 'Mandatory on every screen: Loading, Empty, Error, Success',
                  ),
                  _buildFourStatesDemo(),
                  const SizedBox(height: 24),
                ],

                if (_currentGalleryTab == 'All Components' ||
                    _currentGalleryTab == 'Buttons & Inputs') ...[
                  const SectionHeader(
                    title: 'Buttons (AppButton)',
                    subtitle: 'Gradient primary, secondary, tonal, danger, ghost, loading',
                  ),
                  _buildButtonsSection(),
                  const SizedBox(height: 24),

                  const SectionHeader(
                    title: 'Form Inputs (AppTextField & AppDropdown)',
                    subtitle: '14px radius, floating labels, inline error, prefix icons',
                  ),
                  _buildInputsSection(),
                  const SizedBox(height: 24),

                  const SectionHeader(
                    title: 'Search & Filters',
                    subtitle: 'Debounced search bar and fully rounded filter chips',
                  ),
                  _buildSearchAndFiltersSection(),
                  const SizedBox(height: 24),
                ],

                if (_currentGalleryTab == 'All Components' ||
                    _currentGalleryTab == 'Status & Severity') ...[
                  const SectionHeader(
                    title: 'Status Chips (11 States)',
                    subtitle: 'Rule: Always icon + text + colour, never colour alone',
                  ),
                  _buildStatusChipsSection(),
                  const SizedBox(height: 24),

                  const SectionHeader(
                    title: 'Severity Badges (4 Levels)',
                    subtitle: 'Low, Medium, High, Critical',
                  ),
                  _buildSeverityBadgesSection(),
                  const SizedBox(height: 24),
                ],

                if (_currentGalleryTab == 'All Components' ||
                    _currentGalleryTab == 'Cards & Tiles') ...[
                  const SectionHeader(
                    title: 'Case Cards & Stat Tiles',
                    subtitle: '20px radius, subtle border & shadow, tabular figures',
                  ),
                  _buildCardsSection(),
                  const SizedBox(height: 24),

                  const SectionHeader(
                    title: 'AI Card & Traces',
                    subtitle: 'Purple accent (#7C3AED / #A78BFA), sparkle icon, suggestion label',
                  ),
                  _buildAiCardSection(),
                  const SizedBox(height: 24),

                  const SectionHeader(
                    title: 'Vertical Timeline View',
                    subtitle: 'Real-time status progression from backend status logs',
                  ),
                  _buildTimelineSection(),
                  const SizedBox(height: 24),

                  const SectionHeader(
                    title: 'Volunteers & Avatars',
                    subtitle: 'Workload, availability dot, skills, initials',
                  ),
                  _buildVolunteersSection(),
                  const SizedBox(height: 24),

                  const SectionHeader(
                    title: 'Multi-Step Indicator',
                    subtitle: 'Form flow progression indicator',
                  ),
                  _buildStepIndicatorSection(),
                  const SizedBox(height: 24),
                ],

                if (_currentGalleryTab == 'All Components' ||
                    _currentGalleryTab == 'Dialogs & Sheets') ...[
                  const SectionHeader(
                    title: 'Modals, Sheets & Feedback',
                    subtitle: 'ActionBottomSheet (28px radius), ConfirmDialog, AppSnackbar, Offline banner',
                  ),
                  _buildModalsAndFeedbackSection(),
                  const SizedBox(height: 48),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFourStatesDemo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '1. Loading State (Shimmer Skeleton)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                SizedBox(height: 8),
                SkeletonBox(width: 200, height: 18),
                SizedBox(height: 12),
                SkeletonCard(height: 110),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '2. Empty State',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                EmptyState(
                  title: 'No Applications Found',
                  message: 'You have not submitted any aid requests yet.',
                  actionLabel: 'Apply for Aid',
                  onActionPressed: () {
                    AppSnackbar.showInfo(context, 'Apply action triggered');
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '3. Error State (With Retry)',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                ErrorState(
                  title: 'Unable to Load Data',
                  message: 'Connection timed out. Please check your network and try again.',
                  retryLabel: 'Retry Request',
                  onRetry: () {
                    AppSnackbar.showWarning(context, 'Retrying request...');
                  },
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  '4. Success State',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 12),
                CaseCard(
                  ticketId: 'RAAH-2026-8812',
                  crisisType: 'food',
                  status: 'APPROVED',
                  date: DateTime.now(),
                  summary: 'Family of 6 needs emergency ration packs in Orangi Town.',
                  severity: 'HIGH',
                  applicantName: 'Muhammad Ali',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildButtonsSection() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        AppButton(
          label: 'Gradient Primary',
          onPressed: () {},
          variant: AppButtonVariant.gradientPrimary,
        ),
        AppButton(
          label: 'Secondary',
          onPressed: () {},
          variant: AppButtonVariant.secondary,
        ),
        AppButton(
          label: 'Tonal',
          onPressed: () {},
          variant: AppButtonVariant.tonal,
        ),
        AppButton(
          label: 'Danger',
          onPressed: () {},
          variant: AppButtonVariant.danger,
        ),
        AppButton(
          label: 'Ghost',
          onPressed: () {},
          variant: AppButtonVariant.ghost,
        ),
        const AppButton(
          label: 'Loading...',
          isLoading: true,
          onPressed: null,
        ),
      ],
    );
  }

  Widget _buildInputsSection() {
    return Column(
      children: [
        const AppTextField(
          label: 'Full Name',
          hintText: 'e.g. Fatima Noor',
          prefixIcon: Icons.person_outline_rounded,
        ),
        const SizedBox(height: 12),
        const AppTextField(
          label: 'Password',
          hintText: 'Enter secure password',
          isPassword: true,
        ),
        const SizedBox(height: 12),
        const AppTextField(
          label: 'With Validation Error',
          initialValue: 'invalid-email',
          errorText: 'Please enter a valid email address',
          prefixIcon: Icons.mail_outline_rounded,
        ),
        const SizedBox(height: 12),
        AppDropdown<String>(
          value: _dropdownValue,
          labelText: 'Crisis Type',
          prefixIcon: const Icon(Icons.category_outlined),
          items: const [
            DropdownMenuItem(value: 'food', child: Text('Food Shortage')),
            DropdownMenuItem(value: 'medical', child: Text('Medical Emergency')),
            DropdownMenuItem(value: 'education', child: Text('Education Support')),
            DropdownMenuItem(value: 'emergency_cash', child: Text('Emergency Cash')),
            DropdownMenuItem(value: 'flood_relief', child: Text('Flood Relief')),
          ],
          onChanged: (val) => setState(() => _dropdownValue = val),
        ),
      ],
    );
  }

  Widget _buildSearchAndFiltersSection() {
    return Column(
      children: [
        SearchBarField(
          hintText: 'Search by applicant, ticket ID, or location...',
          onChanged: (query) {},
        ),
        const SizedBox(height: 12),
        FilterChipsBar<String>(
          options: const ['All', 'Food', 'Medical', 'Cash', 'Flood'],
          selectedOption: _selectedFilter,
          onSelected: (val) => setState(() => _selectedFilter = val),
          badgeCountBuilder: (opt) {
            if (opt == 'Food') return 12;
            if (opt == 'Medical') return 4;
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildStatusChipsSection() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _statuses.map((s) => StatusChip(status: s)).toList(),
    );
  }

  Widget _buildSeverityBadgesSection() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _severities.map((s) => SeverityBadge(severity: s)).toList(),
    );
  }

  Widget _buildCardsSection() {
    return Column(
      children: [
        const Row(
          children: [
            Expanded(
              child: StatTile(
                title: 'Pending Review',
                count: 42,
                icon: Icons.hourglass_top_rounded,
                trendLabel: '+12% today',
                isPositiveTrend: false,
              ),
            ),
            SizedBox(width: 12),
            Expanded(
              child: StatTile(
                title: 'Completed Dispatches',
                count: 128,
                icon: Icons.done_all_rounded,
                trendLabel: '+24%',
                isPositiveTrend: true,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        CaseCard(
          ticketId: 'RAAH-2026-9041',
          crisisType: 'medical',
          status: 'AI_PROCESSING',
          date: DateTime.now().subtract(const Duration(hours: 2)),
          summary: 'Urgent insulin supplies required for diabetic patient in Liaquatabad.',
          severity: 'CRITICAL',
          applicantName: 'Zubair Khan',
          onTap: () {
            AppSnackbar.showInfo(context, 'Card tapped: RAAH-2026-9041');
          },
        ),
        const SizedBox(height: 12),
        CaseCard(
          ticketId: 'RAAH-2026-7731',
          crisisType: 'food',
          status: 'DELIVERY_SUBMITTED',
          date: DateTime.now().subtract(const Duration(days: 1)),
          summary: 'Ration delivery submitted by volunteer Tariq. Pending verification.',
          severity: 'MEDIUM',
          applicantName: 'Ayesha Bibi',
          onTap: () {},
        ),
      ],
    );
  }

  Widget _buildAiCardSection() {
    return AICard(
      title: 'AI Assessment & Recommendation',
      badgeText: 'CONFIDENCE: 94%',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Urgency & Severity:',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              SeverityBadge(severity: 'CRITICAL', compact: true),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Recommended Action Plan:',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
          ),
          const SizedBox(height: 4),
          const Text(
            '1. Dispatch 1x Emergency Medical Kit\n2. Assign nearby volunteer with vehicle\n3. Notify applicant via SMS',
            style: TextStyle(fontSize: 13, height: 1.4),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(0.5),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Row(
              children: [
                Icon(Icons.sms_outlined, size: 16),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'SMS Draft: "Aapki darkhwast manzoor kar li gayi hai..."',
                    style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineSection() {
    return TimelineView(
      entries: [
        TimelineEntry(
          status: 'SUBMITTED',
          timestamp: DateTime.now().subtract(const Duration(hours: 5)),
          actor: 'Via Mobile App (Applicant)',
          description: 'Initial aid request submitted with 4 family members.',
        ),
        TimelineEntry(
          status: 'AI_PROCESSING',
          timestamp: DateTime.now().subtract(const Duration(hours: 4, minutes: 50)),
          actor: 'RaahAI Agent Pipeline',
          description: 'Language Urdu detected. Severity calculated: 8.5/10.',
        ),
        TimelineEntry(
          status: 'PENDING_REVIEW',
          timestamp: DateTime.now().subtract(const Duration(hours: 4)),
          actor: 'Assigned to Reception Queue',
          description: 'Awaiting human review and volunteer allocation.',
        ),
        TimelineEntry(
          status: 'APPROVED',
          timestamp: DateTime.now().subtract(const Duration(hours: 2)),
          actor: 'Receptionist: Saima',
          description: 'Case approved. Priority dispatch order created.',
        ),
        TimelineEntry(
          status: 'ASSIGNED',
          timestamp: DateTime.now().subtract(const Duration(minutes: 30)),
          actor: 'Volunteer Tariq Assigned',
          description: 'Volunteer notified and accepted task.',
          isDone: false,
        ),
      ],
    );
  }

  Widget _buildVolunteersSection() {
    return Column(
      children: [
        VolunteerTile(
          name: 'Tariq Mahmood',
          phone: '+92 300 9876543',
          city: 'Karachi, Gulshan',
          skills: const ['Motorcycle', 'First Aid', 'Urdu/Sindhi'],
          activeAssignmentsCount: 1,
          isAvailable: true,
          isSelected: true,
          onTap: () {},
        ),
        const SizedBox(height: 12),
        VolunteerTile(
          name: 'Bilal Ahmed',
          phone: '+92 312 3456789',
          city: 'Karachi, Clifton',
          skills: const ['Car / Van', 'Food Distribution'],
          activeAssignmentsCount: 3,
          isAvailable: false,
          isSelected: false,
          onTap: () {},
        ),
        const SizedBox(height: 16),
        const Row(
          children: [
            Avatar(name: 'Tariq Mahmood', radius: 18),
            SizedBox(width: 8),
            Avatar(name: 'Saima', radius: 18),
            SizedBox(width: 16),
            Text('Quick Phone Link: '),
            PhoneLink(
              phoneNumber: '+923001234567',
              showWhatsApp: true,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStepIndicatorSection() {
    return Column(
      children: [
        StepIndicator(
          currentStep: _currentStep,
          steps: const ['Who', 'Where', 'Need', 'Review'],
          onStepTapped: (idx) => setState(() => _currentStep = idx),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AppButton(
              label: 'Previous',
              variant: AppButtonVariant.ghost,
              onPressed: _currentStep > 0
                  ? () => setState(() => _currentStep--)
                  : null,
            ),
            const SizedBox(width: 12),
            AppButton(
              label: 'Next Step',
              variant: AppButtonVariant.secondary,
              onPressed: _currentStep < 3
                  ? () => setState(() => _currentStep++)
                  : null,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildModalsAndFeedbackSection() {
    return Wrap(
      spacing: 12,
      runSpacing: 12,
      children: [
        AppButton(
          label: 'Open Action Bottom Sheet',
          variant: AppButtonVariant.secondary,
          onPressed: () {
            ActionBottomSheet.show<void>(
              context: context,
              title: 'Assign Volunteer to Case',
              subtitle: 'Select an active volunteer from the registry',
              actions: AppButton(
                label: 'Confirm Assignment',
                fullWidth: true,
                onPressed: () => Navigator.pop(context),
              ),
              child: const VolunteerTile(
                name: 'Tariq Mahmood',
                phone: '+92 300 9876543',
                city: 'Karachi',
                skills: ['Motorcycle', 'First Aid'],
                activeAssignmentsCount: 1,
                isSelected: true,
              ),
            );
          },
        ),
        AppButton(
          label: 'Show Confirm Dialog',
          variant: AppButtonVariant.danger,
          onPressed: () {
            ConfirmDialog.show(
              context,
              title: 'Reject Aid Application?',
              content: 'Are you sure you want to reject case RAAH-2026-9041? An explanation must be recorded.',
              isDanger: true,
              confirmLabel: 'Reject Case',
            );
          },
        ),
        AppButton(
          label: 'Success SnackBar',
          variant: AppButtonVariant.tonal,
          onPressed: () {
            AppSnackbar.showSuccess(context, 'Application submitted successfully!');
          },
        ),
        AppButton(
          label: 'Error SnackBar',
          variant: AppButtonVariant.ghost,
          onPressed: () {
            AppSnackbar.showError(context, 'Failed to update case status.');
          },
        ),
        AppButton(
          label: _showOfflineBanner ? 'Hide Offline Banner' : 'Show Offline Banner',
          variant: AppButtonVariant.secondary,
          onPressed: () {
            setState(() => _showOfflineBanner = !_showOfflineBanner);
          },
        ),
      ],
    );
  }
}
