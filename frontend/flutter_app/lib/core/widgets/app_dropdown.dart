import 'package:flutter/material.dart';

/// Form-styled dropdown conforming to 14px radius and AppTheme inputs.
class AppDropdown<T> extends StatelessWidget {
  const AppDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.labelText,
    this.hintText,
    this.prefixIcon,
    this.errorText,
    this.enabled = true,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;
  final String? labelText;
  final String? hintText;
  final Widget? prefixIcon;
  final String? errorText;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return DropdownButtonFormField<T>(
      value: value,
      isExpanded: true,
      items: items,
      onChanged: enabled ? onChanged : null,
      decoration: InputDecoration(
        labelText: labelText,
        hintText: hintText,
        prefixIcon: prefixIcon,
        errorText: errorText,
      ),
      style: theme.textTheme.bodyMedium,
      dropdownColor: theme.colorScheme.surface,
      borderRadius: BorderRadius.circular(14),
      icon: const Icon(Icons.arrow_drop_down_rounded),
      elevation: 3,
    );
  }
}
