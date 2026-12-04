import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme_extension.dart';
import '../../data/models/application_enums.dart';

/// Selectable crisis category cards matching backend `CrisisType` contract values.
class CrisisTypeCards extends StatelessWidget {
  const CrisisTypeCards({
    super.key,
    required this.selected,
    required this.onSelected,
    this.errorText,
  });

  final CrisisType? selected;
  final ValueChanged<CrisisType> onSelected;
  final String? errorText;

  IconData _iconFor(CrisisType type) {
    switch (type) {
      case CrisisType.food:
        return Icons.restaurant_rounded;
      case CrisisType.medical:
        return Icons.medical_services_rounded;
      case CrisisType.education:
        return Icons.school_rounded;
      case CrisisType.emergencyCash:
        return Icons.payments_rounded;
      case CrisisType.floodRelief:
        return Icons.flood_rounded;
      case CrisisType.shelter:
        return Icons.house_rounded;
      case CrisisType.other:
        return Icons.category_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: CrisisType.values.map((type) {
            final isSelected = selected == type;
            return InkWell(
              onTap: () => onSelected(type),
              borderRadius: BorderRadius.circular(14),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                constraints: const BoxConstraints(minWidth: 140, minHeight: 54),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: isSelected
                      ? appTheme.primarySoft
                      : theme.colorScheme.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isSelected
                        ? theme.colorScheme.primary
                        : appTheme.borderColor,
                    width: isSelected ? 1.6 : 1,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _iconFor(type),
                      size: 20,
                      color: isSelected
                          ? theme.colorScheme.primary
                          : theme.textTheme.bodySmall?.color,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      type.displayLabel,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight:
                            isSelected ? FontWeight.w700 : FontWeight.w500,
                        color: isSelected ? theme.colorScheme.primary : null,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
        if (errorText != null) ...[
          const SizedBox(height: 6),
          Text(
            errorText!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: appTheme.statusObjectionRaised,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ],
    );
  }
}

/// Accessible family size stepper (`1` to `30`) with >= 48dp tap targets.
class FamilySizeStepper extends StatelessWidget {
  const FamilySizeStepper({
    super.key,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.max = 30,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final int max;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appTheme = context.appTheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: appTheme.borderColor),
      ),
      child: Row(
        children: [
          Icon(
            Icons.groups_outlined,
            size: 20,
            color: theme.textTheme.bodySmall?.color,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Family size',
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          IconButton(
            onPressed: value > min ? () => onChanged(value - 1) : null,
            icon: const Icon(Icons.remove_circle_outline_rounded),
            tooltip: 'Decrease family size',
          ),
          SizedBox(
            width: 36,
            child: Text(
              '$value',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          IconButton(
            onPressed: value < max ? () => onChanged(value + 1) : null,
            icon: const Icon(Icons.add_circle_outline_rounded),
            tooltip: 'Increase family size',
          ),
        ],
      ),
    );
  }
}
