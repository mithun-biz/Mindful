/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/config/app_constants.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/habit_goal_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/models/habit_model.dart';
import 'package:mindful/providers/productivity/habits_provider.dart';
import 'package:mindful/ui/common/default_segmented_button.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/habits/habit_visuals.dart';

/// Opens the modal bottom sheet for creating or editing a [Habit].
///
/// Returns `true` if the existing habit was deleted, `false` otherwise.
Future<bool> showHabitEditorSheet(
  BuildContext context, {
  Habit? habit,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AnimationStyle(
      duration: AppConstants.defaultAnimDuration,
      curve: Curves.easeOutCubic,
      reverseDuration: const Duration(milliseconds: 220),
      reverseCurve: Curves.easeInCubic,
    ),
    builder: (sheetContext) => HabitEditorSheet(habit: habit),
  );
  return result ?? false;
}

/// Modal bottom sheet form for creating, editing, archiving, or deleting a habit.
class HabitEditorSheet extends ConsumerStatefulWidget {
  const HabitEditorSheet({super.key, this.habit});

  final Habit? habit;

  @override
  ConsumerState<HabitEditorSheet> createState() => _HabitEditorSheetState();
}

class _HabitEditorSheetState extends ConsumerState<HabitEditorSheet> {
  final _formKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _targetController;
  late final TextEditingController _unitController;

  late int _iconIndex;
  late String _colorHex;
  late List<bool> _scheduledDays;
  late HabitGoalType _goalType;
  late List<int> _reminderMinutes;
  bool _isSaving = false;

  bool get _isEditing => widget.habit != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.habit;
    _nameController = TextEditingController(text: existing?.name ?? '');
    _descriptionController =
        TextEditingController(text: existing?.description ?? '');
    _targetController = TextEditingController(
      text: (existing != null && existing.goalType != HabitGoalType.check)
          ? existing.goalTarget.toString()
          : '10',
    );
    _unitController = TextEditingController(text: existing?.goalUnit ?? '');

    _iconIndex = existing?.iconIndex ?? 0;
    _colorHex = existing?.colorHex ?? habitColorHexes.first;
    _scheduledDays = (existing != null && existing.scheduledDays.length == 7)
        ? List<bool>.from(existing.scheduledDays)
        : List<bool>.filled(7, true);
    _goalType = existing?.goalType ?? HabitGoalType.check;
    _reminderMinutes = List<int>.from(
      HabitStreakUtils.decodeReminderTimes(existing?.reminderTimesJson),
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _targetController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  Future<void> _addReminder() async {
    final initial = _reminderMinutes.isEmpty
        ? const TimeOfDay(hour: 9, minute: 0)
        : TimeOfDay(
            hour: ((_reminderMinutes.last + 60) % 1440) ~/ 60,
            minute: (_reminderMinutes.last + 60) % 60,
          );

    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
    );
    if (picked == null || !mounted) return;

    final minutes = picked.hour * 60 + picked.minute;
    if (_reminderMinutes.contains(minutes)) return;

    setState(() {
      _reminderMinutes = [..._reminderMinutes, minutes]..sort();
    });
  }

  void _removeReminder(int minutes) {
    setState(() {
      _reminderMinutes =
          _reminderMinutes.where((m) => m != minutes).toList(growable: false);
    });
  }

  void _toggleDay(int index) {
    final selectedCount = _scheduledDays.where((d) => d).length;
    if (_scheduledDays[index] && selectedCount <= 1) {
      // Keep at least one scheduled day so streaks and daily targets remain meaningful.
      return;
    }
    setState(() {
      _scheduledDays[index] = !_scheduledDays[index];
    });
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    final notifier = ref.read(habitsProvider.notifier);

    final parsedTarget = int.tryParse(_targetController.text.trim()) ?? 1;
    final effectiveTarget =
        _goalType == HabitGoalType.check ? 1 : (parsedTarget < 1 ? 1 : parsedTarget);
    final effectiveUnit = _goalType == HabitGoalType.check
        ? ''
        : (_unitController.text.trim().isNotEmpty
            ? _unitController.text.trim()
            : (_goalType == HabitGoalType.duration ? 'min' : ''));

    try {
      final existing = widget.habit;
      if (existing == null) {
        await notifier.createHabit(
          name: _nameController.text,
          description: _descriptionController.text,
          iconIndex: _iconIndex,
          colorHex: _colorHex,
          scheduledDays: _scheduledDays,
          goalType: _goalType,
          goalTarget: effectiveTarget,
          goalUnit: effectiveUnit,
          reminderMinutes: _reminderMinutes,
        );
      } else {
        await notifier.updateHabit(
          existing.copyWith(
            name: _nameController.text.trim(),
            description: _descriptionController.text.trim(),
            iconIndex: _iconIndex,
            colorHex: _colorHex,
            scheduledDays: _scheduledDays,
            goalType: _goalType,
            goalTarget: effectiveTarget,
            goalUnit: effectiveUnit,
            reminderTimesJson:
                HabitStreakUtils.encodeReminderTimes(_reminderMinutes),
          ),
        );
      }
      if (mounted) Navigator.of(context).pop(false);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _toggleArchive() async {
    final existing = widget.habit;
    if (existing == null || _isSaving) return;

    setState(() => _isSaving = true);
    try {
      await ref
          .read(habitsProvider.notifier)
          .archiveHabit(existing.id, isArchived: !existing.isArchived);
      if (mounted) Navigator.of(context).pop(false);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmDelete() async {
    final existing = widget.habit;
    if (existing == null || _isSaving) return;

    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: 'habit_delete_confirm_${existing.id}',
      icon: FluentIcons.delete_24_filled,
      title: context.locale.habit_delete_action,
      info: 'Delete "${existing.name}" and all of its completion history?',
      positiveLabel: context.locale.habit_delete_action,
    );
    if (!confirmed || !mounted) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(habitsProvider.notifier).deleteHabit(existing.id);
      if (!mounted) return;
      context.showSnackAlert(
        context.locale.habit_deleted_snack,
        icon: FluentIcons.delete_20_filled,
      );
      Navigator.of(context).pop(true);
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accentColor = parseHabitColor(
      _colorHex,
      fallback: Theme.of(context).colorScheme.primary,
    );
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.85,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scrollController) => Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: Column(
          children: [
            /// Header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: accentColor.withAlpha(36),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      iconForHabit(_iconIndex),
                      color: accentColor,
                      size: 22,
                    ),
                  ),
                  12.hBox,
                  Expanded(
                    child: StyledText(
                      _isEditing
                          ? context.locale.habit_edit_title
                          : context.locale.habit_create_title,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  FilledButton(
                    onPressed: _isSaving ? null : _save,
                    child: Text(context.locale.save_button),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            /// Form body
            Expanded(
              child: Form(
                key: _formKey,
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                  children: [
                    /// Name
                    TextFormField(
                      controller: _nameController,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      decoration: InputDecoration(
                        labelText: context.locale.habit_name_label,
                        hintText: context.locale.habit_name_hint,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Please enter a habit name';
                        }
                        return null;
                      },
                    ),
                    12.vBox,

                    /// Description
                    TextFormField(
                      controller: _descriptionController,
                      textCapitalization: TextCapitalization.sentences,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: context.locale.habit_description_label,
                        hintText: context.locale.habit_description_hint,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    20.vBox,

                    /// Color picker
                    _SectionLabel(label: context.locale.habit_color_label),
                    8.vBox,
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        for (final hex in habitColorHexes)
                          _ColorSwatch(
                            color: parseHabitColor(hex),
                            isSelected: _colorHex.toUpperCase() == hex,
                            onTap: () => setState(() => _colorHex = hex),
                          ),
                      ],
                    ),
                    20.vBox,

                    /// Icon picker
                    _SectionLabel(label: context.locale.habit_icon_label),
                    8.vBox,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < habitIcons.length; i++)
                          _IconOption(
                            icon: habitIcons[i],
                            accentColor: accentColor,
                            isSelected: _iconIndex == i,
                            onTap: () => setState(() => _iconIndex = i),
                          ),
                      ],
                    ),
                    20.vBox,

                    /// Scheduled weekdays (Mon=0..Sun=6)
                    _SectionLabel(
                      label: context.locale.habit_schedule_days_label,
                    ),
                    8.vBox,
                    Row(
                      children: [
                        for (var i = 0; i < 7; i++) ...[
                          Expanded(
                            child: _WeekdayChip(
                              label: formatHabitWeekdayShort(context, i),
                              isSelected: _scheduledDays[i],
                              accentColor: accentColor,
                              onTap: () => _toggleDay(i),
                            ),
                          ),
                          if (i < 6) 4.hBox,
                        ],
                      ],
                    ),
                    20.vBox,

                    /// Goal type
                    _SectionLabel(label: context.locale.habit_goal_type_label),
                    8.vBox,
                    DefaultSegmentedButton<HabitGoalType>(
                      selected: _goalType,
                      onChanged: (next) => setState(() => _goalType = next),
                      segments: [
                        SegmentItem(
                          value: HabitGoalType.check,
                          label: context.locale.habit_goal_type_check,
                        ),
                        SegmentItem(
                          value: HabitGoalType.count,
                          label: context.locale.habit_goal_type_count,
                        ),
                        SegmentItem(
                          value: HabitGoalType.duration,
                          label: context.locale.habit_goal_type_duration,
                        ),
                      ],
                    ),

                    if (_goalType != HabitGoalType.check) ...[
                      12.vBox,
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: _targetController,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                              ],
                              decoration: InputDecoration(
                                labelText:
                                    context.locale.habit_goal_target_label,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              validator: (value) {
                                if (_goalType == HabitGoalType.check) {
                                  return null;
                                }
                                final parsed =
                                    int.tryParse(value?.trim() ?? '');
                                if (parsed == null || parsed < 1) {
                                  return 'Min 1';
                                }
                                return null;
                              },
                            ),
                          ),
                          12.hBox,
                          Expanded(
                            child: TextFormField(
                              controller: _unitController,
                              textCapitalization: TextCapitalization.none,
                              decoration: InputDecoration(
                                labelText: context.locale.habit_goal_unit_label,
                                hintText: _goalType == HabitGoalType.duration
                                    ? 'min'
                                    : context.locale.habit_goal_unit_hint,
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    20.vBox,

                    /// Multiple daily reminders
                    Row(
                      children: [
                        Expanded(
                          child: _SectionLabel(
                            label: context.locale.habit_reminders_label,
                          ),
                        ),
                        TextButton.icon(
                          onPressed: _addReminder,
                          icon: const Icon(
                            FluentIcons.clock_alarm_20_regular,
                            size: 18,
                          ),
                          label: Text(context.locale.habit_add_reminder_button),
                        ),
                      ],
                    ),
                    4.vBox,
                    if (_reminderMinutes.isEmpty)
                      RoundedContainer(
                        circularRadius: 14,
                        alignment: Alignment.centerLeft,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        child: StyledText(
                          context.locale.habit_no_reminders_hint,
                          fontSize: 13,
                          isSubtitle: true,
                        ),
                      )
                    else
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final minutes in _reminderMinutes)
                            InputChip(
                              avatar: Icon(
                                FluentIcons.clock_16_regular,
                                size: 16,
                                color: accentColor,
                              ),
                              label: Text(
                                formatReminderMinutes(context, minutes),
                              ),
                              onDeleted: () => _removeReminder(minutes),
                            ),
                        ],
                      ),

                    /// Archive / Delete actions when editing
                    if (_isEditing) ...[
                      28.vBox,
                      const Divider(),
                      12.vBox,
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isSaving ? null : _toggleArchive,
                              icon: Icon(
                                widget.habit!.isArchived
                                    ? FluentIcons.archive_arrow_back_20_regular
                                    : FluentIcons.archive_20_regular,
                                size: 18,
                              ),
                              label: Text(
                                widget.habit!.isArchived
                                    ? context.locale.habit_unarchive_action
                                    : context.locale.habit_archive_action,
                              ),
                            ),
                          ),
                          12.hBox,
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: _isSaving ? null : _confirmDelete,
                              style: OutlinedButton.styleFrom(
                                foregroundColor:
                                    Theme.of(context).colorScheme.error,
                                side: BorderSide(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .error
                                      .withAlpha(120),
                                ),
                              ),
                              icon: const Icon(
                                FluentIcons.delete_20_regular,
                                size: 18,
                              ),
                              label: Text(context.locale.habit_delete_action),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return StyledText(
      label,
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: Theme.of(context).colorScheme.primary,
    );
  }
}

class _ColorSwatch extends StatelessWidget {
  const _ColorSwatch({
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: isSelected
              ? Border.all(
                  color: Theme.of(context).colorScheme.onSurface,
                  width: 2.5,
                )
              : null,
        ),
        child: isSelected
            ? const Icon(
                FluentIcons.checkmark_16_filled,
                color: Colors.white,
                size: 18,
              )
            : null,
      ),
    );
  }
}

class _IconOption extends StatelessWidget {
  const _IconOption({
    required this.icon,
    required this.accentColor,
    required this.isSelected,
    required this.onTap,
  });

  final IconData icon;
  final Color accentColor;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor.withAlpha(46)
              : Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isSelected ? accentColor : Colors.transparent,
            width: 1.8,
          ),
        ),
        child: Icon(
          icon,
          size: 22,
          color: isSelected
              ? accentColor
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _WeekdayChip extends StatelessWidget {
  const _WeekdayChip({
    required this.label,
    required this.isSelected,
    required this.accentColor,
    required this.onTap,
  });

  final String label;
  final bool isSelected;
  final Color accentColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shortLabel = label.length > 2 ? label.substring(0, 2) : label;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? accentColor
              : Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: StyledText(
          shortLabel,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: isSelected
              ? Colors.white
              : Theme.of(context).colorScheme.onSurfaceVariant,
          maxLines: 1,
        ),
      ),
    );
  }
}
