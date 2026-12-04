import 'package:flutter/material.dart';

/// Multi-step flow progress indicator used in multi-step forms like applicant submission.
class StepIndicator extends StatelessWidget {
  const StepIndicator({
    super.key,
    required this.currentStep,
    required this.steps,
    this.onStepTapped,
  });

  final int currentStep;
  final List<String> steps;
  final ValueChanged<int>? onStepTapped;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Row(
      children: List.generate(steps.length * 2 - 1, (index) {
        if (index.isOdd) {
          final stepBefore = index ~/ 2;
          final isPast = stepBefore < currentStep;
          return Expanded(
            child: Container(
              height: 2,
              color: isPast ? primary : theme.dividerColor,
            ),
          );
        }

        final stepIndex = index ~/ 2;
        final isDone = stepIndex < currentStep;
        final isCurrent = stepIndex == currentStep;

        return InkWell(
          onTap: onStepTapped != null ? () => onStepTapped!(stepIndex) : null,
          borderRadius: BorderRadius.circular(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isCurrent
                      ? primary
                      : isDone
                          ? primary.withOpacity(0.15)
                          : theme.colorScheme.surface,
                  border: Border.all(
                    color: isCurrent || isDone ? primary : theme.dividerColor,
                    width: 2,
                  ),
                ),
                child: Center(
                  child: isDone
                      ? Icon(Icons.check_rounded, size: 16, color: primary)
                      : Text(
                          '${stepIndex + 1}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: isCurrent
                                ? theme.colorScheme.onPrimary
                                : theme.textTheme.bodyMedium?.color?.withOpacity(0.6),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                steps[stepIndex],
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 11,
                  fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                  color: isCurrent
                      ? primary
                      : theme.textTheme.bodySmall?.color?.withOpacity(0.7),
                ),
              ),
            ],
          ),
        );
      }),
    );
  }
}
