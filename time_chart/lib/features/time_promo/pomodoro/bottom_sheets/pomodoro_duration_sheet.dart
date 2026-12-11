// ============================================================
// FILE: lib/features/pomodoro/bottom_sheets/pomodoro_duration_sheet.dart
// PURPOSE: Bottom Sheet for Selecting & Customizing Pomodoro Duration
// STYLED AFTER: lib/features/notes/bottom_sheet/note_actions_bottom_sheet.dart
// ============================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:time_chart/widgets/standard_bottom_sheet_header.dart';
import 'package:time_chart/widgets/app_snackbar.dart';
import '../models/pomodoro_session_model.dart';
import '../providers/pomodoro_provider.dart';

class PomodoroDurationSheet extends StatefulWidget {
  const PomodoroDurationSheet({super.key});

  static Future<void> show(BuildContext context) {
    PomodoroProvider pomodoro;
    try {
      pomodoro = Provider.of<PomodoroProvider>(context, listen: false);
    } catch (_) {
      pomodoro = PomodoroProvider();
    }
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useSafeArea: true,
      builder: (_) => ChangeNotifierProvider<PomodoroProvider>.value(
        value: pomodoro,
        child: const PomodoroDurationSheet(),
      ),
    );
  }

  @override
  State<PomodoroDurationSheet> createState() => _PomodoroDurationSheetState();
}

class _PomodoroDurationSheetState extends State<PomodoroDurationSheet> {
  late TextEditingController _customController;
  int _customMinutes = 25;
  late PomodoroMode _initialMode;
  late int _initialMinutes;

  List<int> _getPresetsForMode(PomodoroMode mode) {
    switch (mode) {
      case PomodoroMode.deepFocus:
        return const [10, 15, 20, 25, 30, 45, 50, 60, 90, 120, 180, 240];
      case PomodoroMode.shortBreak:
        return const [3, 5, 8, 10, 12, 15];
      case PomodoroMode.longBreak:
        return const [10, 15, 20, 25, 30, 45];
    }
  }

  @override
  void initState() {
    super.initState();
    final pomodoro = context.read<PomodoroProvider>();
    _initialMode = pomodoro.mode;
    _initialMinutes = pomodoro.targetMinutes;
    _customMinutes = pomodoro.targetMinutes;
    _customController = TextEditingController(text: '$_customMinutes');
  }

  void _cancelAndRestore(PomodoroProvider pomodoro) {
    pomodoro.setMode(_initialMode);
    pomodoro.setPresetMinutes(_initialMinutes);
    Navigator.pop(context);
  }

  @override
  void dispose() {
    _customController.dispose();
    super.dispose();
  }

  void _applyCustom(PomodoroProvider pomodoro) {
    final parsed = int.tryParse(_customController.text) ?? _customMinutes;
    final clamped = parsed.clamp(1, 240);
    HapticFeedback.mediumImpact();
    pomodoro.setPresetMinutes(clamped);
    AppSnackbar.success('Sprint duration set', description: '$clamped minutes');
    Navigator.pop(context);
  }

  void _adjustMinutes(int delta) {
    HapticFeedback.selectionClick();
    setState(() {
      _customMinutes = (_customMinutes + delta).clamp(1, 240);
      _customController.text = '$_customMinutes';
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return AnimatedPadding(
      duration: const Duration(milliseconds: 160),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: DraggableScrollableSheet(
        initialChildSize: 0.88,
        minChildSize: 0.5,
        maxChildSize: 0.95,
        expand: false,
        builder: (context, scrollController) {
          return ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: Material(
              color: theme.colorScheme.surface,
              child: SafeArea(
                top: false,
                bottom: false,
                child: Column(
                  children: [
                    // Standard Header
                    StandardBottomSheetHeader(
                      title: 'Sprint Duration',
                      subtitle: 'Set custom minutes or choose a preset',
                      icon: Icons.timer_outlined,
                      showDragHandle: true,
                      showDivider: true,
                    ),

                    // Content Body
                    Expanded(
                      child: Consumer<PomodoroProvider>(
                        builder: (context, pomodoro, _) {
                          return ListView(
                            controller: scrollController,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 14,
                            ),
                            children: [
                              // Mode Switcher Capsule
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: colorScheme.surfaceContainerHighest
                                      .withValues(alpha: isDark ? 0.4 : 0.6),
                                  borderRadius: BorderRadius.circular(24),
                                  border: Border.all(
                                    color: colorScheme.outlineVariant
                                        .withValues(alpha: 0.3),
                                  ),
                                ),
                                child: Row(
                                  children: PomodoroMode.values.map((mode) {
                                    final isSelected = pomodoro.mode == mode;
                                    return Expanded(
                                      child: GestureDetector(
                                        onTap: () {
                                          HapticFeedback.selectionClick();
                                          pomodoro.setMode(mode);
                                          setState(() {
                                            _customMinutes =
                                                mode.defaultMinutes;
                                            _customController.text =
                                                '${mode.defaultMinutes}';
                                          });
                                        },
                                        child: AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 200,
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 8,
                                          ),
                                          decoration: BoxDecoration(
                                            gradient: isSelected
                                                ? LinearGradient(
                                                    colors: mode.gradient,
                                                  )
                                                : null,
                                            borderRadius: BorderRadius.circular(
                                              20,
                                            ),
                                            boxShadow: isSelected
                                                ? [
                                                    BoxShadow(
                                                      color: mode.gradient.first
                                                          .withValues(
                                                            alpha: 0.3,
                                                          ),
                                                      blurRadius: 8,
                                                      offset: const Offset(
                                                        0,
                                                        2,
                                                      ),
                                                    ),
                                                  ]
                                                : null,
                                          ),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Icon(
                                                mode.icon,
                                                size: 14,
                                                color: isSelected
                                                    ? Colors.black
                                                    : colorScheme
                                                          .onSurfaceVariant,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                mode.label,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: isSelected
                                                      ? FontWeight.w900
                                                      : FontWeight.w600,
                                                  color: isSelected
                                                      ? Colors.black
                                                      : colorScheme
                                                            .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    );
                                  }).toList(),
                                ),
                              ),

                              const SizedBox(height: 14),

                              // Custom Duration Input Card
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isDark
                                      ? colorScheme.surfaceContainer
                                      : colorScheme.surface,
                                  borderRadius: BorderRadius.circular(18),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Icon(
                                          Icons.tune_rounded,
                                          size: 16,
                                          color: colorScheme.primary,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          'Custom Timer (1 - 240 mins)',
                                          style: TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w700,
                                            color: colorScheme.primary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        // Decrement Button
                                        IconButton.filledTonal(
                                          onPressed: () => _adjustMinutes(-5),
                                          icon: const Icon(
                                            Icons.remove_rounded,
                                            size: 20,
                                          ),
                                          style: IconButton.styleFrom(
                                            backgroundColor: colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.7),
                                            foregroundColor:
                                                colorScheme.onSurface,
                                            padding: const EdgeInsets.all(12),
                                          ),
                                        ),
                                        const SizedBox(width: 12),

                                        // Number Text Field
                                        Expanded(
                                          child: Container(
                                            height: 52,
                                            alignment: Alignment.center,
                                            decoration: BoxDecoration(
                                              color: colorScheme
                                                  .surfaceContainerHighest
                                                  .withValues(
                                                    alpha: isDark ? 0.35 : 0.5,
                                                  ),
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                            child: TextField(
                                              controller: _customController,
                                              keyboardType:
                                                  TextInputType.number,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontSize: 22,
                                                fontWeight: FontWeight.w900,
                                                color: colorScheme.onSurface,
                                              ),
                                              inputFormatters: [
                                                FilteringTextInputFormatter
                                                    .digitsOnly,
                                                LengthLimitingTextInputFormatter(
                                                  3,
                                                ),
                                              ],
                                              decoration: const InputDecoration(
                                                border: InputBorder.none,
                                                isDense: true,
                                                contentPadding: EdgeInsets.zero,
                                                suffixText: 'min ',
                                                suffixStyle: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              onChanged: (val) {
                                                final n = int.tryParse(val);
                                                if (n != null) {
                                                  _customMinutes = n;
                                                }
                                              },
                                            ),
                                          ),
                                        ),

                                        const SizedBox(width: 12),

                                        // Increment Button
                                        IconButton.filledTonal(
                                          onPressed: () => _adjustMinutes(5),
                                          icon: const Icon(
                                            Icons.add_rounded,
                                            size: 20,
                                          ),
                                          style: IconButton.styleFrom(
                                            backgroundColor: colorScheme
                                                .surfaceContainerHighest
                                                .withValues(alpha: 0.7),
                                            foregroundColor:
                                                colorScheme.onSurface,
                                            padding: const EdgeInsets.all(12),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),

                                    // Quick Adjustment Pills
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceAround,
                                      children: [-10, -1, 1, 10].map((d) {
                                        final text = d > 0 ? '+$d' : '$d';
                                        return InkWell(
                                          onTap: () => _adjustMinutes(d),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 12,
                                              vertical: 4,
                                            ),
                                            decoration: BoxDecoration(
                                              color: colorScheme
                                                  .surfaceContainerHighest
                                                  .withValues(alpha: 0.5),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              '$text m',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                    const SizedBox(height: 14),

                                    // Apply Custom Button
                                    SizedBox(
                                      width: double.infinity,
                                      height: 50,
                                      child: ElevatedButton.icon(
                                        onPressed: () => _applyCustom(pomodoro),
                                        icon: const Icon(
                                          Icons.check_rounded,
                                          size: 20,
                                        ),
                                        label: const Text(
                                          'Set Custom Duration',
                                          style: TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                            height: 1.1,
                                          ),
                                        ),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: colorScheme.primary,
                                          foregroundColor: Colors.black,
                                          elevation: 0,
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 12,
                                          ),
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),

                              const SizedBox(height: 18),

                              // Presets Section Header
                              Padding(
                                padding: const EdgeInsets.only(
                                  left: 4,
                                  bottom: 10,
                                ),
                                child: Text(
                                  'QUICK PRESETS',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.8,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),

                              // Grid of Presets
                              GridView.builder(
                                shrinkWrap: true,
                                physics: const NeverScrollableScrollPhysics(),
                                gridDelegate:
                                    const SliverGridDelegateWithFixedCrossAxisCount(
                                      crossAxisCount: 3,
                                      crossAxisSpacing: 10,
                                      mainAxisSpacing: 10,
                                      childAspectRatio: 1.55,
                                    ),
                                itemCount: _getPresetsForMode(
                                  pomodoro.mode,
                                ).length,
                                itemBuilder: (context, index) {
                                  final min = _getPresetsForMode(
                                    pomodoro.mode,
                                  )[index];
                                  final isSelected =
                                      pomodoro.targetMinutes == min;

                                  return Material(
                                    color: Colors.transparent,
                                    child: InkWell(
                                      onTap: () {
                                        HapticFeedback.selectionClick();
                                        pomodoro.setPresetMinutes(min);
                                        AppSnackbar.success(
                                          'Sprint duration set',
                                          description:
                                              '$min minutes (${pomodoro.mode.label})',
                                        );
                                        Navigator.pop(context);
                                      },
                                      borderRadius: BorderRadius.circular(16),
                                      child: Container(
                                        decoration: BoxDecoration(
                                          color: isDark
                                              ? colorScheme.surfaceContainer
                                              : colorScheme.surface,
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          border: Border.all(
                                            color: isSelected
                                                ? colorScheme.primary
                                                : colorScheme.outlineVariant
                                                      .withValues(alpha: 0.25),
                                            width: isSelected ? 1.5 : 1.0,
                                          ),
                                        ),
                                        child: Center(
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Text(
                                                '$min',
                                                style: TextStyle(
                                                  fontSize: 20,
                                                  fontWeight: FontWeight.w900,
                                                  color: isSelected
                                                      ? colorScheme.primary
                                                      : colorScheme.onSurface,
                                                ),
                                              ),
                                              Text(
                                                'MINUTES',
                                                style: TextStyle(
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.w700,
                                                  letterSpacing: 0.5,
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          );
                        },
                      ),
                    ),

                    // Actions Footer (Cancel & Save Duration)
                    Container(
                      decoration: BoxDecoration(
                        color: isDark ? colorScheme.surface : theme.cardColor,
                        border: Border(
                          top: BorderSide(
                            color: colorScheme.outlineVariant.withValues(
                              alpha: 0.2,
                            ),
                            width: 1,
                          ),
                        ),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        12,
                        16,
                        14 + MediaQuery.of(context).padding.bottom,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () => _cancelAndRestore(
                                  context.read<PomodoroProvider>(),
                                ),
                                child: const Text(
                                  'Cancel',
                                  style: TextStyle(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: SizedBox(
                              height: 50,
                              child: ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: colorScheme.primary,
                                  foregroundColor: colorScheme.onPrimary,
                                  elevation: 0,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                ),
                                onPressed: () => _applyCustom(
                                  context.read<PomodoroProvider>(),
                                ),
                                child: const Text(
                                  'Save Duration',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 15,
                                    height: 1.1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
