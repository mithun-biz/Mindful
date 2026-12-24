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
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/habit_goal_type.dart';
import 'package:mindful/core/enums/item_position.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/models/habit_model.dart';
import 'package:mindful/providers/productivity/habits_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/empty_list_indicator.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/scaffold_shell.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/common/usage_glance_card.dart';
import 'package:mindful/ui/screens/focus/focus_timeline/sliver_heatmap_calender.dart';
import 'package:mindful/ui/screens/habits/habit_editor_sheet.dart';
import 'package:mindful/ui/screens/habits/habit_visuals.dart';

/// Detail view for a single habit showing streaks, completion stats, and an
/// interactive monthly heatmap calendar for inspecting and toggling past days.
class HabitDetailScreen extends ConsumerStatefulWidget {
  const HabitDetailScreen({super.key, required this.habitId});

  final int habitId;

  @override
  ConsumerState<HabitDetailScreen> createState() => _HabitDetailScreenState();
}

class _HabitDetailScreenState extends ConsumerState<HabitDetailScreen> {
  DateTime _selectedDay = DateTime.now().dateOnly;
  DateTimeRange _monthRange = DateTime.now().monthRange;

  Future<void> _openEditor(Habit habit) async {
    final deleted = await showHabitEditorSheet(context, habit: habit);
    if (deleted && mounted) {
      Navigator.of(context).maybePop();
    }
  }

  Map<DateTime, int> _buildMonthlyHeatmapData(
    Habit habit,
    Map<DateTime, HabitLog>? logs,
  ) {
    final result = <DateTime, int>{};
    if (logs == null) return result;

    final start = _monthRange.start.dateOnly;
    final end = _monthRange.end.dateOnly;
    for (final entry in logs.entries) {
      final day = entry.key.dateOnly;
      if (day.isBefore(start) || day.isAfter(end)) continue;
      final log = entry.value;
      final intensity = log.value > 0 ? log.value : (log.isCompleted ? 1 : 0);
      if (intensity > 0) {
        result[day] = intensity;
      }
    }
    return result;
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(habitsProvider);
    final habit = state.habits.where((h) => h.id == widget.habitId).firstOrNull;

    if (habit == null) {
      return ScaffoldShell(
        items: [
          NavbarItem(
            icon: FluentIcons.checkmark_circle_20_regular,
            filledIcon: FluentIcons.checkmark_circle_20_filled,
            titleText: context.locale.habits_screen_title,
            sliverBody: CustomScrollView(
              slivers: [
                EmptyListIndicator(
                  info: context.locale.habit_deleted_snack,
                ).sliver,
              ],
            ),
          ),
        ],
      );
    }

    final accentColor = parseHabitColor(
      habit.colorHex,
      fallback: Theme.of(context).colorScheme.primary,
    );
    final logs = state.logsByHabit[habit.id];
    final currentStreak = state.currentStreakFor(habit);
    final bestStreak = state.bestStreakFor(habit);
    final totalCompletions = computeTotalCompletions(logs);
    final completionRate = computeHabitCompletionRate(habit, logs);
    final reminders = HabitStreakUtils.decodeReminderTimes(
      habit.reminderTimesJson,
    );
    final heatmapData = _buildMonthlyHeatmapData(habit, logs);
    final isSelectedCompleted = state.isCompletedOn(habit.id, _selectedDay);
    final selectedValue = state.valueOn(habit.id, _selectedDay);
    final isSelectedScheduled = HabitStreakUtils.isScheduledOn(
      habit.scheduledDays,
      _selectedDay,
    );

    return ScaffoldShell(
      appBarExpandedHeight: 160,
      items: [
        NavbarItem(
          icon: FluentIcons.checkmark_circle_20_regular,
          filledIcon: FluentIcons.checkmark_circle_20_filled,
          titleText: habit.name,
          actions: [
            IconButton(
              tooltip: habit.isArchived
                  ? context.locale.habit_unarchive_action
                  : context.locale.habit_archive_action,
              icon: Icon(
                habit.isArchived
                    ? FluentIcons.archive_arrow_back_20_regular
                    : FluentIcons.archive_20_regular,
              ),
              onPressed: () => ref
                  .read(habitsProvider.notifier)
                  .archiveHabit(habit.id, isArchived: !habit.isArchived),
            ),
            IconButton(
              tooltip: context.locale.habit_edit_title,
              icon: const Icon(FluentIcons.edit_20_regular),
              onPressed: () => _openEditor(habit),
            ),
          ],
          sliverBody: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              /// Habit overview card
              RoundedContainer(
                circularRadius: 24,
                padding: const EdgeInsets.all(16),
                color: accentColor.withAlpha(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: accentColor.withAlpha(42),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            iconForHabit(habit.iconIndex),
                            color: accentColor,
                            size: 26,
                          ),
                        ),
                        12.hBox,
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              StyledText(
                                formatScheduledDaysSummary(
                                  context,
                                  habit.scheduledDays,
                                ),
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: accentColor,
                              ),
                              if (habit.goalType != HabitGoalType.check)
                                StyledText(
                                  'Daily goal: ${formatHabitProgress(context, habit, habit.goalTarget).split('/').last.trim()}',
                                  fontSize: 13,
                                  isSubtitle: true,
                                ),
                            ],
                          ),
                        ),
                        if (habit.isArchived)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: StyledText(
                              context.locale.habits_archived_heading,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    if (habit.description.trim().isNotEmpty) ...[
                      12.vBox,
                      StyledText(
                        habit.description.trim(),
                        fontSize: 14,
                      ),
                    ],
                    if (reminders.isNotEmpty) ...[
                      12.vBox,
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final mins in reminders)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: Theme.of(context).colorScheme.surface,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    FluentIcons.clock_alarm_16_regular,
                                    size: 14,
                                    color: accentColor,
                                  ),
                                  4.hBox,
                                  StyledText(
                                    formatReminderMinutes(context, mins),
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ).sliver,

              12.vSliverBox,

              /// 2x2 Stats cards
              Row(
                children: [
                  Expanded(
                    child: UsageGlanceCard(
                      icon: FluentIcons.fire_20_filled,
                      title: context.locale.habit_streak_current,
                      info: '$currentStreak',
                      position: ItemPosition.topLeft,
                      isPrimary: currentStreak > 0,
                    ),
                  ),
                  4.hBox,
                  Expanded(
                    child: UsageGlanceCard(
                      icon: FluentIcons.trophy_20_filled,
                      title: context.locale.habit_streak_best,
                      info: '$bestStreak',
                      position: ItemPosition.topRight,
                    ),
                  ),
                ],
              ).sliver,
              4.vSliverBox,
              Row(
                children: [
                  Expanded(
                    child: UsageGlanceCard(
                      icon: FluentIcons.checkmark_circle_20_filled,
                      title: 'Total completions',
                      info: '$totalCompletions',
                      position: ItemPosition.bottomLeft,
                    ),
                  ),
                  4.hBox,
                  Expanded(
                    child: UsageGlanceCard(
                      icon: FluentIcons.data_trending_20_filled,
                      title: 'Completion rate',
                      info: '${(completionRate * 100).round()}%',
                      position: ItemPosition.bottomRight,
                    ),
                  ),
                ],
              ).sliver,

              /// Heatmap calendar section
              ContentSectionHeader(title: context.locale.habit_heatmap_title)
                  .sliver,

              /// Selected day inspector / quick toggle card
              _SelectedDayCheckInCard(
                habit: habit,
                selectedDay: _selectedDay,
                isScheduled: isSelectedScheduled,
                isCompleted: isSelectedCompleted,
                value: selectedValue,
                accentColor: accentColor,
                onToggle: () => ref
                    .read(habitsProvider.notifier)
                    .toggleHabitCompletion(habit.id, date: _selectedDay),
                onIncrement: (delta) => ref
                    .read(habitsProvider.notifier)
                    .incrementHabitProgress(
                      habit.id,
                      delta: delta,
                      date: _selectedDay,
                    ),
              ).sliver,

              12.vSliverBox,

              /// Reusable Mindful heatmap calendar
              SliverHeatMapCalendar(
                heatmapData: heatmapData,
                onDayChanged: (day) =>
                    setState(() => _selectedDay = day.dateOnly),
                onMonthChanged: (month) =>
                    setState(() => _monthRange = month.monthRange),
              ),

              const SliverTabsBottomPadding(),
            ],
          ),
        ),
      ],
    );
  }
}

class _SelectedDayCheckInCard extends StatelessWidget {
  const _SelectedDayCheckInCard({
    required this.habit,
    required this.selectedDay,
    required this.isScheduled,
    required this.isCompleted,
    required this.value,
    required this.accentColor,
    required this.onToggle,
    required this.onIncrement,
  });

  final Habit habit;
  final DateTime selectedDay;
  final bool isScheduled;
  final bool isCompleted;
  final int value;
  final Color accentColor;
  final VoidCallback onToggle;
  final ValueChanged<int> onIncrement;

  @override
  Widget build(BuildContext context) {
    final isToday = selectedDay.dateOnly == DateTime.now().dateOnly;
    final dateLabel = isToday
        ? '${context.locale.day_today} • ${selectedDay.dateStringShort(context)}'
        : selectedDay.dateString(context);
    final step = quickIncrementStep(habit);

    return RoundedContainer(
      circularRadius: 20,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StyledText(
                  dateLabel,
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
                2.vBox,
                StyledText(
                  habit.goalType == HabitGoalType.check
                      ? (isCompleted
                          ? 'Completed'
                          : (isScheduled ? 'Not completed' : 'Rest day'))
                      : formatHabitProgress(context, habit, value),
                  fontSize: 13,
                  isSubtitle: !isCompleted,
                  color: isCompleted ? accentColor : null,
                ),
              ],
            ),
          ),
          if (habit.goalType != HabitGoalType.check) ...[
            IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              onPressed: value > 0 ? () => onIncrement(-step) : null,
              icon: const Icon(FluentIcons.subtract_16_filled, size: 18),
            ),
            4.hBox,
            IconButton.filledTonal(
              visualDensity: VisualDensity.compact,
              onPressed: () => onIncrement(step),
              icon: const Icon(FluentIcons.add_16_filled, size: 18),
            ),
            6.hBox,
          ],
          FilledButton.icon(
            onPressed: onToggle,
            style: FilledButton.styleFrom(
              backgroundColor: isCompleted
                  ? accentColor
                  : Theme.of(context).colorScheme.surfaceContainerHighest,
              foregroundColor: isCompleted
                  ? Colors.white
                  : Theme.of(context).colorScheme.onSurface,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            icon: Icon(
              isCompleted
                  ? FluentIcons.checkmark_16_filled
                  : FluentIcons.circle_16_regular,
              size: 16,
            ),
            label: Text(isCompleted ? 'Done' : 'Mark'),
          ),
        ],
      ),
    );
  }
}
