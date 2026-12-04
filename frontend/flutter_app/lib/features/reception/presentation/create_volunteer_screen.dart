import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:raahai/core/router/app_routes.dart';
import 'package:raahai/core/theme/app_theme_extension.dart';
import 'package:raahai/core/widgets/app_button.dart';
import 'package:raahai/core/widgets/app_snackbar.dart';
import 'package:raahai/core/widgets/app_text_field.dart';
import 'package:raahai/features/reception/application/create_volunteer_controller.dart';
import 'package:raahai/features/reception/data/models/volunteer_models.dart';

/// Form screen for receptionists and admins to register a new field volunteer.
class CreateVolunteerScreen extends ConsumerStatefulWidget {
  const CreateVolunteerScreen({super.key});

  @override
  ConsumerState<CreateVolunteerScreen> createState() =>
      _CreateVolunteerScreenState();
}

class _CreateVolunteerScreenState extends ConsumerState<CreateVolunteerScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _cityController = TextEditingController(text: 'Karachi');
  final _areaController = TextEditingController();
  final _customSkillController = TextEditingController();
  final _passwordController = TextEditingController();

  final List<String> _selectedSkills = [];
  bool _isAvailable = true;
  bool _createAccount = false;

  static const List<String> _suggestedCities = [
    'Karachi',
    'Lahore',
    'Islamabad',
    'Rawalpindi',
    'Peshawar',
    'Quetta',
    'Multan',
    'Faisalabad',
  ];

  static const List<String> _suggestedSkills = [
    'First Aid',
    'Driving & Logistics',
    'Food Distribution',
    'Medical Relief',
    'Flood Rescue',
    'Warehouse & Sorting',
    'Translation & Comms',
    'Shelter Setup',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _cityController.dispose();
    _areaController.dispose();
    _customSkillController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _toggleSkill(String skill) {
    setState(() {
      if (_selectedSkills.contains(skill)) {
        _selectedSkills.remove(skill);
      } else {
        _selectedSkills.add(skill);
      }
    });
  }

  void _addCustomSkill() {
    final text = _customSkillController.text.trim();
    if (text.isNotEmpty && !_selectedSkills.contains(text)) {
      setState(() {
        _selectedSkills.add(text);
        _customSkillController.clear();
      });
    }
  }

  Future<void> _handleSubmit() async {
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    final phone = _phoneController.text.trim();
    final email = _emailController.text.trim();
    final city = _cityController.text.trim();
    final area = _areaController.text.trim();
    final password = _createAccount ? _passwordController.text.trim() : null;

    final input = CreateVolunteerInput(
      fullName: name,
      phone: phone,
      email: email.isNotEmpty ? email : null,
      city: city.isNotEmpty ? city : 'Karachi',
      area: area.isNotEmpty ? area : null,
      skills: _selectedSkills,
      isAvailable: _isAvailable,
      password: password,
    );

    final controller = ref.read(createVolunteerControllerProvider.notifier);
    final created = await controller.submit(input);

    if (mounted) {
      if (created != null) {
        AppSnackbar.show(
          context,
          message: 'Volunteer "${created.fullName}" registered successfully!',
          type: AppSnackbarType.success,
        );
        context.go(AppRoutes.receptionVolunteerDetailPath(created.id));
      } else {
        final err = ref.read(createVolunteerControllerProvider).errorMessage;
        AppSnackbar.show(
          context,
          message: err ?? 'Could not register volunteer. Please check the inputs.',
          type: AppSnackbarType.error,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;
    final state = ref.watch(createVolunteerControllerProvider);

    return Scaffold(
      backgroundColor: theme.colorScheme.surface,
      appBar: AppBar(
        title: const Text(
          'Register Field Volunteer',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => context.pop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header intro
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withOpacity(0.06),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: theme.colorScheme.primary.withOpacity(0.15),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.person_add_alt_1_rounded,
                          color: theme.colorScheme.primary,
                          size: 28,
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Field Personnel Onboarding',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: theme.colorScheme.primary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Register verified volunteers for humanitarian aid dispatch, food kit deliveries, and emergency medical missions.',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurface.withOpacity(0.75),
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  if (state.errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.error.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: theme.colorScheme.error.withOpacity(0.3),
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

                  // Section 1: Personal Details
                  _buildSectionTitle(theme, 'Personal & Contact Details'),
                  const SizedBox(height: 12),

                  AppTextField(
                    controller: _nameController,
                    label: 'Full Name *',
                    hintText: 'e.g. Tariq Mehmood',
                    prefixIcon: Icons.badge_outlined,
                    validator: (v) {
                      if (v == null || v.trim().length < 2) {
                        return 'Enter a valid name (at least 2 characters)';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  AppTextField(
                    controller: _phoneController,
                    label: 'Phone Number *',
                    hintText: 'e.g. 03001234567 or +923001234567',
                    prefixIcon: Icons.phone_outlined,
                    keyboardType: TextInputType.phone,
                    validator: (v) {
                      if (v == null || v.trim().length < 7) {
                        return 'Enter a valid phone number';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  AppTextField(
                    controller: _emailController,
                    label: 'Email Address (Optional)',
                    hintText: 'e.g. tariq@volunteer.org',
                    prefixIcon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                  ),

                  const SizedBox(height: 28),

                  // Section 2: Operational Location
                  _buildSectionTitle(theme, 'Operational Location'),
                  const SizedBox(height: 8),
                  Text(
                    'Select or enter primary operating city:',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.7),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _suggestedCities.map((c) {
                      final isSelected = _cityController.text == c;
                      return ChoiceChip(
                        label: Text(c),
                        selected: isSelected,
                        onSelected: (selected) {
                          if (selected) {
                            setState(() => _cityController.text = c);
                          }
                        },
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 12),

                  AppTextField(
                    controller: _cityController,
                    label: 'City *',
                    hintText: 'e.g. Karachi',
                    prefixIcon: Icons.location_city_outlined,
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'City is required';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  AppTextField(
                    controller: _areaController,
                    label: 'Area / Sector / Union Council (Optional)',
                    hintText: 'e.g. Saddar / Gulshan-e-Iqbal / UC-4',
                    prefixIcon: Icons.map_outlined,
                  ),

                  const SizedBox(height: 28),

                  // Section 3: Skills & Specializations
                  _buildSectionTitle(theme, 'Skills & Relief Capabilities'),
                  const SizedBox(height: 8),
                  Text(
                    'Select applicable humanitarian skills for smart dispatch matching:',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withOpacity(0.7),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _suggestedSkills.map((s) {
                      final isSelected = _selectedSkills.contains(s);
                      return FilterChip(
                        label: Text(s),
                        selected: isSelected,
                        onSelected: (_) => _toggleSkill(s),
                        selectedColor: theme.colorScheme.primaryContainer,
                      );
                    }).toList(),
                  ),

                  const SizedBox(height: 12),

                  // Custom skill input row
                  Row(
                    children: [
                      Expanded(
                        child: AppTextField(
                          controller: _customSkillController,
                          hintText: 'Add custom skill (e.g. Boat Operator)',
                          prefixIcon: Icons.add_circle_outline_rounded,
                          onSubmitted: (_) => _addCustomSkill(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton(
                        onPressed: _addCustomSkill,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Add'),
                      ),
                    ],
                  ),

                  if (_selectedSkills.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: _selectedSkills.map((s) {
                        return Chip(
                          label: Text(s, style: const TextStyle(fontSize: 12)),
                          deleteIcon: const Icon(Icons.close_rounded, size: 16),
                          onDeleted: () => _toggleSkill(s),
                        );
                      }).toList(),
                    ),
                  ],

                  const SizedBox(height: 28),

                  // Section 4: Initial Availability
                  _buildSectionTitle(theme, 'Availability Status'),
                  const SizedBox(height: 8),

                  Container(
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: appTheme.borderColor),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: SwitchListTile.adaptive(
                        title: const Text(
                          'Available for immediate field dispatch',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                        ),
                        subtitle: Text(
                          _isAvailable
                              ? 'Volunteer can be allocated to incoming verified cases.'
                              : 'Volunteer will be marked Off-duty.',
                          style: TextStyle(
                            fontSize: 12,
                            color: theme.colorScheme.onSurface.withOpacity(0.65),
                          ),
                        ),
                        value: _isAvailable,
                        onChanged: (val) => setState(() => _isAvailable = val),
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // Section 5: Mobile App Account Provisioning
                  _buildSectionTitle(theme, 'Mobile App Access (Optional)'),
                  const SizedBox(height: 8),

                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: appTheme.borderColor),
                    ),
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(
                        children: [
                          SwitchListTile.adaptive(
                            contentPadding: EdgeInsets.zero,
                            title: const Text(
                              'Provision Volunteer Login Account',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            subtitle: Text(
                              'Enables the volunteer to log into the RaahAI Field Volunteer app using their phone number.',
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.onSurface.withOpacity(0.65),
                              ),
                            ),
                            value: _createAccount,
                            onChanged: (val) => setState(() => _createAccount = val),
                          ),
                          if (_createAccount) ...[
                            const Divider(height: 20),
                            AppTextField(
                              controller: _passwordController,
                              label: 'Temporary Login Password *',
                              hintText: 'Minimum 6 characters',
                              prefixIcon: Icons.lock_outline_rounded,
                              isPassword: true,
                              validator: (v) {
                                if (_createAccount &&
                                    (v == null || v.trim().length < 6)) {
                                  return 'Password must be at least 6 characters';
                                }
                                return null;
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 36),

                  // Submit Button
                  AppButton(
                    text: 'Register Volunteer',
                    icon: Icons.person_add_rounded,
                    isLoading: state.isSubmitting,
                    onPressed: state.isSubmitting ? null : _handleSubmit,
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSectionTitle(ThemeData theme, String title) {
    return Text(
      title,
      style: theme.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w700,
        color: theme.colorScheme.onSurface,
      ),
    );
  }
}
