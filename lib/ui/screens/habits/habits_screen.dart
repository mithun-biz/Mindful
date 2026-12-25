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
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/models/habit_model.dart';
import 'package:mindful/providers/productivity/habits_provider.dart';
import 'package:mindful/ui/common/default_fab_button.dart';
import 'package:mindful/ui/common/default_refresh_indicator.dart';
import 'package:mindful/ui/common/default_segmented_button.dart';
import 'package:mindful/ui/common/empty_list_indicator.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/scaffold_shell.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/screens/habits/habit_detail_screen.dart';
import 'package:mindful/ui/screens/habits/habit_editor_sheet.dart';
import 'package:mindful/ui/screens/habits/habit_visuals.dart';

/// Main screen for tracking daily habits, progress rings, streaks, and
/// weekly check-ins. Refreshes from Drift on app resume so native notification
/// actions (e.g. "Mark Done") appear immediately.
class HabitsScreen extends ConsumerStatefulWidget {
  const HabitsScreen({super.key});

  @override
  ConsumerState<HabitsScreen> createState() => _HabitsScreenState();
}

class _HabitsScreenState extends ConsumerState<HabitsScreen>
    with WidgetsBindingObserver {
  DateTime _selectedDay = DateTime.now().dateOnly;
  bool _showArchived = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(habitsProvider.notifier).refreshFromDb();
    }
  }

  void _shiftWeek(int deltaWeeks) {
    setState(() {
      _selectedDay = DateTime(
        _selectedDay.year,
        _selectedDay.month,
        _selectedDay.day + deltaWeeks * 7,
      );
    });
  }

  void _openDetail(Habit habit) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => HabitDetailScreen(habitId: habit.id),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final habitsState = ref.watch(habitsProvider);
    final activeHabits = habitsState.activeHabits;
    final archivedHabits = habitsState.archivedHabits;
    final displayedHabits = _showArchived ? archivedHabits : activeHabits;

    final scheduledCount =
        habitsState.scheduledTodayCount(referenceDate: _selectedDay);
    final completedCount =
        habitsState.completedTodayCount(referenceDate: _selectedDay);

    // Keep scheduled habits for the selected day at the top in active view.
    final orderedHabits = _showArchived
        ? displayedHabits
        : [
            ...displayedHabits.where(
              (h) => HabitStreakUtils.isScheduledOn(
                h.scheduledDays,
                _selectedDay,
              ),
            ),
            ...displayedHabits.where(
              (h) => !HabitStreakUtils.isScheduledOn(
                h.scheduledDays,
                _selectedDay,
              ),
            ),
          ];

    return ScaffoldShell(
      appBarExpandedHeight: 160,
      items: [
        NavbarItem(
          icon: FluentIcons.checkmark_circle_20_regular,
          filledIcon: FluentIcons.checkmark_circle_20_filled,
          titleText: context.locale.habits_screen_title,
          fab: DefaultFabButton(
            heroTag: 'habits_add_fab',
            icon: FluentIcons.add_20_filled,
            label: context.locale.habit_create_title,
            onPressed: () => showHabitEditorSheet(context),
          ),
          sliverBody: DefaultRefreshIndicator(
            onRefresh: () => ref.read(habitsProvider.notifier).refreshFromDb(),
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              slivers: [
                /// Daily summary header
                _DailySummaryHeader(
                  selectedDay: _selectedDay,
                  completedCount: completedCount,
                  scheduledCount: scheduledCount,
                ).sliver,

                12.vSliverBox,

                /// Interactive weekly day strip
                _WeeklyDayStrip(
                  selectedDay: _selectedDay,
                  habitsState: habitsState,
                  onDaySelected: (day) =>
                      setState(() => _selectedDay = day.dateOnly),
                  onPreviousWeek: () => _shiftWeek(-1),
                  onNextWeek: () => _shiftWeek(1),
                  onJumpToToday: () =>
                      setState(() => _selectedDay = DateTime.now().dateOnly),
                ).sliver,

                14.vSliverBox,

                /// Active / Archived filter toggle
                DefaultSegmentedButton<bool>(
                  selected: _showArchived,
                  onChanged: (value) => setState(() => _showArchived = value),
                  segments: [
                    SegmentItem(
                      value: false,
                      icon: FluentIcons.checkmark_circle_20_regular,
                      filledIcon: FluentIcons.checkmark_circle_20_filled,
                      label:
                          '${context.locale.timer_status_active} (${activeHabits.length})',
                    ),
                    SegmentItem(
                      value: true,
                      icon: FluentIcons.archive_20_regular,
                      filledIcon: FluentIcons.archive_20_filled,
                      label:
                          '${context.locale.habits_archived_heading} (${archivedHabits.length})',
                    ),
                  ],
                ).sliver,

                12.vSliverBox,

                /// Habits list / loading / empty state
                if (habitsState.isLoading && habitsState.habits.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 64),
                    child: Center(child: CircularProgressIndicator()),
                  ).sliver
                else if (orderedHabits.isEmpty)
                  EmptyListIndicator(
                    isHappy: _showArchived,
                    info: _showArchived
                        ? 'No archived habits.'
                        : context.locale.habits_empty_hint,
                  ).sliver
                else
                  SliverList.separated(
                    itemCount: orderedHabits.length,
                    separatorBuilder: (_, __) => 8.vBox,
                    itemBuilder: (context, index) {
                      final habit = orderedHabits[index];
                      final isScheduled = HabitStreakUtils.isScheduledOn(
                        habit.scheduledDays,
                        _selectedDay,
                      );
                      final isCompleted = habitsState.isCompletedOn(
                        habit.id,
                        _selectedDay,
                      );
                      final value = habitsState.valueOn(
                        habit.id,
                        _selectedDay,
                      );
                      final currentStreak =
                          habitsState.currentStreakFor(habit);

                      return _HabitCard(
                        habit: habit,
                        isScheduled: isScheduled,
                        isCompleted: isCompleted,
                        value: value,
                        currentStreak: currentStreak,
                        onTap: () => _openDetail(habit),
                        onToggle: () => ref
                            .read(habitsProvider.notifier)
                            .toggleHabitCompletion(
                              habit.id,
                              date: _selectedDay,
                            ),
                        onIncrement: () => ref
                            .read(habitsProvider.notifier)
                            .incrementHabitProgress(
                              habit.id,
                              delta: quickIncrementStep(habit),
                              date: _selectedDay,
                            ),
                      );
                    },
                  ),

                const SliverTabsBottomPadding(),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _DailySummaryHeader extends StatelessWidget {
  const _DailySummaryHeader({
    required this.selectedDay,
    required this.completedCount,
    required this.scheduledCount,
  });

  final DateTime selectedDay;
  final int completedCount;
  final int scheduledCount;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final isToday = selectedDay.dateOnly == DateTime.now().dateOnly;
    final progress = scheduledCount > 0
        ? (completedCount / scheduledCount).clamp(0.0, 1.0)
        : 0.0;

    return RoundedContainer(
      circularRadius: 24,
      padding: const EdgeInsets.all(16),
      color: colorScheme.secondaryContainer,
      child: Row(
        children: [
          SizedBox(
            width: 56,
            height: 56,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 6,
                    strokeCap: StrokeCap.round,
                    backgroundColor: colorScheme.surface.withAlpha(140),
                    color: colorScheme.primary,
                  ),
                ),
                StyledText(
                  scheduledCount > 0 ? '${(progress * 100).round()}%' : '—',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                  color: colorScheme.onSecondaryContainer,
                ),
              ],
            ),
          ),
          16.hBox,
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StyledText(
                  isToday
                      ? context.locale.day_today
                      : selectedDay.dateString(context),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: colorScheme.onSecondaryContainer,
                ),
                4.vBox,
                StyledText(
                  isToday
                      ? context.locale.habit_done_today_count(
                          completedCount,
                          scheduledCount,
                        )
                      : '$completedCount / $scheduledCount completed',
                  fontSize: 13,
                  color: colorScheme.onSecondaryContainer.withAlpha(200),
                ),
              ],
            ),
          ),
          if (scheduledCount > 0 && completedCount >= scheduledCount)
            Icon(
              FluentIcons.trophy_24_filled,
              color: colorScheme.primary,
              size: 28,
            ),
        ],
      ),
    );
  }
}

class _WeeklyDayStrip extends StatelessWidget {
  const _WeeklyDayStrip({
    required this.selectedDay,
    required this.habitsState,
    required this.onDaySelected,
    required this.onPreviousWeek,
    required this.onNextWeek,
    required this.onJumpToToday,
  });

  final DateTime selectedDay;
  final HabitsState habitsState;
  final ValueChanged<DateTime> onDaySelected;
  final VoidCallback onPreviousWeek;
  final VoidCallback onNextWeek;
  final VoidCallback onJumpToToday;

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now().dateOnly;
    final weekStart = selectedDay.startOfWeek;
    final isTodayInWeek =
        !today.isBefore(weekStart) && !today.isAfter(selectedDay.endOfWeek);
    final colorScheme = Theme.of(context).colorScheme;

    return RoundedContainer(
      circularRadius: 20,
      padding: const EdgeInsets.fromLTRB(6, 6, 6, 10),
      child: Column(
        children: [
          Row(
            children: [
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(FluentIcons.chevron_left_20_filled, size: 18),
                onPressed: onPreviousWeek,
              ),
              Expanded(
                child: Center(
                  child: StyledText(
                    '${weekStart.dateStringShort(context)} – ${weekStart.add(const Duration(days: 6)).dateStringShort(context)}',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).hintColor,
                  ),
                ),
              ),
              if (!isTodayInWeek)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: context.locale.day_today,
                  icon: const Icon(
                    FluentIcons.arrow_counterclockwise_20_regular,
                    size: 16,
                  ),
                  onPressed: onJumpToToday,
                ),
              IconButton(
                visualDensity: VisualDensity.compact,
                icon: const Icon(FluentIcons.chevron_right_20_filled, size: 18),
                onPressed: onNextWeek,
              ),
            ],
          ),
          4.vBox,
          Row(
            children: [
              for (var i = 0; i < 7; i++) ...[
                Expanded(
                  child: _WeekDayCell(
                    day: DateTime(
                      weekStart.year,
                      weekStart.month,
                      weekStart.day + i,
                    ),
                    weekdayLabel: formatHabitWeekdayShort(context, i),
                    isSelected: DateTime(
                          weekStart.year,
                          weekStart.month,
                          weekStart.day + i,
                        ) ==
                        selectedDay.dateOnly,
                    isToday: DateTime(
                          weekStart.year,
                          weekStart.month,
                          weekStart.day + i,
                        ) ==
                        today,
                    scheduledCount: habitsState.scheduledTodayCount(
                      referenceDate: DateTime(
                        weekStart.year,
                        weekStart.month,
                        weekStart.day + i,
                      ),
                    ),
                    completedCount: habitsState.completedTodayCount(
                      referenceDate: DateTime(
                        weekStart.year,
                        weekStart.month,
                        weekStart.day + i,
                      ),
                    ),
                    colorScheme: colorScheme,
                    onTap: () => onDaySelected(
                      DateTime(
                        weekStart.year,
                        weekStart.month,
                        weekStart.day + i,
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _WeekDayCell extends StatelessWidget {
  const _WeekDayCell({
    required this.day,
    required this.weekdayLabel,
    required this.isSelected,
    required this.isToday,
    required this.scheduledCount,
    required this.completedCount,
    required this.colorScheme,
    required this.onTap,
  });

  final DateTime day;
  final String weekdayLabel;
  final bool isSelected;
  final bool isToday;
  final int scheduledCount;
  final int completedCount;
  final ColorScheme colorScheme;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final shortLabel =
        weekdayLabel.length > 2 ? weekdayLabel.substring(0, 2) : weekdayLabel;
    final allDone = scheduledCount > 0 && completedCount >= scheduledCount;
    final someDone = completedCount > 0;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.symmetric(horizontal: 2),
        padding: const EdgeInsets.symmetric(vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? colorScheme.primary
              : (isToday ? colorScheme.primaryContainer.withAlpha(110) : null),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            StyledText(
              shortLabel,
              fontSize: 11,
              color: isSelected
                  ? colorScheme.onPrimary.withAlpha(220)
                  : Theme.of(context).hintColor,
            ),
            4.vBox,
            StyledText(
              '${day.day}',
              fontSize: 14,
              fontWeight:
                  isSelected || isToday ? FontWeight.bold : FontWeight.w500,
              color: isSelected ? colorScheme.onPrimary : null,
            ),
            4.vBox,
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: someDone
                    ? (isSelected
                        ? colorScheme.onPrimary
                        : (allDone
                            ? colorScheme.primary
                            : colorScheme.primary.withAlpha(120)))
                    : Colors.transparent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HabitCard extends StatelessWidget {
  const _HabitCard({
    required this.habit,
    required this.isScheduled,
    required this.isCompleted,
    required this.value,
    required this.currentStreak,
    required this.onTap,
    required this.onToggle,
    required this.onIncrement,
  });

  final Habit habit;
  final bool isScheduled;
  final bool isCompleted;
  final int value;
  final int currentStreak;
  final VoidCallback onTap;
  final VoidCallback onToggle;
  final VoidCallback onIncrement;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accentColor = parseHabitColor(
      habit.colorHex,
      fallback: colorScheme.primary,
    );
    final reminderCount =
        HabitStreakUtils.decodeReminderTimes(habit.reminderTimesJson).length;
    final isMeasurable = habit.goalType != HabitGoalType.check;
    final progress = habit.goalTarget > 0
        ? (value / habit.goalTarget).clamp(0.0, 1.0)
        : (isCompleted ? 1.0 : 0.0);

    return Opacity(
      opacity: isScheduled || habit.isArchived ? 1.0 : 0.68,
      child: RoundedContainer(
        circularRadius: 20,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        onPressed: onTap,
        child: Row(
          children: [
            /// Icon badge with color accent
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: accentColor.withAlpha(isCompleted ? 48 : 28),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                iconForHabit(habit.iconIndex),
                color: accentColor,
                size: 22,
              ),
            ),
            12.hBox,

            /// Title, progress / description, streak & reminder badges
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StyledText(
                    habit.name,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  2.vBox,
                  if (isMeasurable)
                    StyledText(
                      formatHabitProgress(context, habit, value),
                      fontSize: 12,
                      color: isCompleted ? accentColor : null,
                      isSubtitle: !isCompleted,
                    )
                  else if (habit.description.trim().isNotEmpty)
                    StyledText(
                      habit.description.trim(),
                      fontSize: 12,
                      isSubtitle: true,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    )
                  else if (!isScheduled)
                    const StyledText(
                      'Rest day',
                      fontSize: 12,
                      isSubtitle: true,
                    ),
                  6.vBox,
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _MiniBadge(
                        icon: FluentIcons.fire_16_filled,
                        label: '$currentStreak',
                        color: currentStreak > 0
                            ? const Color(0xFFEF6C00)
                            : Theme.of(context).hintColor,
                      ),
                      if (reminderCount > 0)
                        _MiniBadge(
                          icon: FluentIcons.clock_alarm_16_regular,
                          label: '$reminderCount',
                          color: accentColor,
                        ),
                    ],
                  ),
                ],
              ),
            ),
            8.hBox,

            /// Completion toggle or progress ring + quick `+` button
            if (isMeasurable) ...[
              InkWell(
                onTap: onToggle,
                borderRadius: BorderRadius.circular(24),
                child: SizedBox(
                  width: 40,
                  height: 40,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox.expand(
                        child: CircularProgressIndicator(
                          value: progress,
                          strokeWidth: 4,
                          strokeCap: StrokeCap.round,
                          backgroundColor: accentColor.withAlpha(35),
                          color: accentColor,
                        ),
                      ),
                      if (isCompleted)
                        Icon(
                          FluentIcons.checkmark_16_filled,
                          size: 18,
                          color: accentColor,
                        )
                      else
                        StyledText(
                          '$value',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.onSurface,
                        ),
                    ],
                  ),
                ),
              ),
              4.hBox,
              IconButton.filledTonal(
                onPressed: onIncrement,
                visualDensity: VisualDensity.compact,
                style: IconButton.styleFrom(
                  backgroundColor: accentColor.withAlpha(32),
                  foregroundColor: accentColor,
                ),
                icon: const Icon(FluentIcons.add_16_filled, size: 18),
              ),
            ] else
              InkWell(
                onTap: onToggle,
                borderRadius: BorderRadius.circular(24),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isCompleted ? accentColor : Colors.transparent,
                    border: Border.all(
                      color: isCompleted
                          ? accentColor
                          : colorScheme.outline.withAlpha(140),
                      width: 2,
                    ),
                  ),
                  child: isCompleted
                      ? const Icon(
                          FluentIcons.checkmark_16_filled,
                          color: Colors.white,
                          size: 20,
                        )
                      : null,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _MiniBadge extends StatelessWidget {
  const _MiniBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(24),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          3.hBox,
          StyledText(
            label,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ],
      ),
    );
  }
}
