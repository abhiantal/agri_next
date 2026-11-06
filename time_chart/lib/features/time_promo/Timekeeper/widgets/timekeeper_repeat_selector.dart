import 'package:flutter/material.dart';

class TimekeeperRepeatSelector extends StatelessWidget {
  final Set<int> selectedDays;
  final ValueChanged<Set<int>> onChanged;

  const TimekeeperRepeatSelector({
    super.key,
    required this.selectedDays,
    required this.onChanged,
  });

  static const List<Map<String, dynamic>> _days = [
    {'day': 1, 'label': 'M', 'name': 'Monday'},
    {'day': 2, 'label': 'T', 'name': 'Tuesday'},
    {'day': 3, 'label': 'W', 'name': 'Wednesday'},
    {'day': 4, 'label': 'T', 'name': 'Thursday'},
    {'day': 5, 'label': 'F', 'name': 'Friday'},
    {'day': 6, 'label': 'S', 'name': 'Saturday'},
    {'day': 7, 'label': 'S', 'name': 'Sunday'},
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final isEveryday = selectedDays.length == 7;
    final isWeekdays =
        selectedDays.length == 5 && selectedDays.containsAll({1, 2, 3, 4, 5});
    final isWeekends =
        selectedDays.length == 2 && selectedDays.containsAll({6, 7});
    final isOnce = selectedDays.isEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Quick Presets Row
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildPresetChip(
                label: 'Once',
                isSelected: isOnce,
                onTap: () => onChanged({}),
                colorScheme: colorScheme,
              ),
              const SizedBox(width: 8),
              _buildPresetChip(
                label: 'Everyday',
                isSelected: isEveryday,
                onTap: () => onChanged({1, 2, 3, 4, 5, 6, 7}),
                colorScheme: colorScheme,
              ),
              const SizedBox(width: 8),
              _buildPresetChip(
                label: 'Weekdays',
                isSelected: isWeekdays,
                onTap: () => onChanged({1, 2, 3, 4, 5}),
                colorScheme: colorScheme,
              ),
              const SizedBox(width: 8),
              _buildPresetChip(
                label: 'Weekends',
                isSelected: isWeekends,
                onTap: () => onChanged({6, 7}),
                colorScheme: colorScheme,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // Day Circles (M, T, W, T, F, S, S)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: _days.map((item) {
            final day = item['day'] as int;
            final label = item['label'] as String;
            final isSelected = selectedDays.contains(day);

            return InkWell(
              onTap: () {
                final updated = Set<int>.from(selectedDays);
                if (isSelected) {
                  updated.remove(day);
                } else {
                  updated.add(day);
                }
                onChanged(updated);
              },
              borderRadius: BorderRadius.circular(22),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? colorScheme.primary
                      : colorScheme.surfaceContainerHighest.withValues(
                          alpha: 0.6,
                        ),
                  border: Border.all(
                    color: isSelected
                        ? colorScheme.primary
                        : colorScheme.outline.withValues(alpha: 0.2),
                    width: isSelected ? 2 : 1,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: colorScheme.primary.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 14,
                    color: isSelected
                        ? colorScheme.onPrimary
                        : colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildPresetChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    required ColorScheme colorScheme,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? colorScheme.primary.withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}
