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
import 'package:intl/intl.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/habit_goal_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/models/habit_model.dart';

/// Curated set of Fluent icons available for habits.
/// Stored in Drift as `iconIndex` pointing into this list.
const List<IconData> habitIcons = [
  FluentIcons.checkmark_circle_24_filled,
  FluentIcons.book_open_24_filled,
  FluentIcons.drop_24_filled,
  FluentIcons.run_24_filled,
  FluentIcons.heart_pulse_24_filled,
  FluentIcons.brain_circuit_24_filled,
  FluentIcons.sleep_24_filled,
  FluentIcons.food_apple_24_filled,
  FluentIcons.leaf_three_24_filled,
  FluentIcons.dumbbell_24_filled,
  FluentIcons.music_note_2_24_filled,
  FluentIcons.pen_24_filled,
  FluentIcons.target_arrow_24_filled,
  FluentIcons.savings_24_filled,
  FluentIcons.weather_sunny_24_filled,
  FluentIcons.star_24_filled,
];

/// Curated accent colors stored as `#RRGGBB` hex strings in Drift.
const List<String> habitColorHexes = [
  '#6750A4',
  '#1565C0',
  '#006874',
  '#2E7D32',
  '#558B2F',
  '#EF6C00',
  '#D84315',
  '#C2185B',
  '#6A1B9A',
  '#455A64',
];

/// Returns the [IconData] matching [iconIndex], falling back cleanly.
IconData iconForHabit(int iconIndex) {
  if (iconIndex < 0 || iconIndex >= habitIcons.length) {
    return habitIcons.first;
  }
  return habitIcons[iconIndex];
}

/// Parses a `#RRGGBB` or `#AARRGGBB` hex string into a [Color].
Color parseHabitColor(String hex, {Color fallback = const Color(0xFF6750A4)}) {
  var cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    cleaned = 'FF$cleaned';
  }
  if (cleaned.length != 8) return fallback;
  final value = int.tryParse(cleaned, radix: 16);
  return value != null ? Color(value) : fallback;
}

/// Formats reminder minutes since midnight (`0..1439`) using locale formatting.
String formatReminderMinutes(BuildContext context, int minutes) {
  final clamped = minutes.clamp(0, 1439);
  final tod = TimeOfDay(hour: clamped ~/ 60, minute: clamped % 60);
  return tod.format(context);
}

/// Returns the localized short weekday label for [dayIndex] where Mon=0 .. Sun=6.
String formatHabitWeekdayShort(BuildContext context, int dayIndex) {
  // 2024-01-01 is guaranteed to be a Monday.
  final refDate = DateTime(2024, 1, 1 + dayIndex.clamp(0, 6));
  return DateFormat.E(Localizations.localeOf(context).languageCode)
      .format(refDate);
}

/// Returns a human-readable summary of scheduled days (Mon=0..Sun=6).
String formatScheduledDaysSummary(
  BuildContext context,
  List<bool> scheduledDays,
) {
  final selectedIndices = <int>[
    for (var i = 0; i < scheduledDays.length && i < 7; i++)
      if (scheduledDays[i]) i,
  ];
  if (selectedIndices.isEmpty) return '—';
  if (selectedIndices.length == 7) return 'Every day';
  if (selectedIndices.length == 5 &&
      selectedIndices.every((i) => i >= 0 && i <= 4)) {
    return 'Weekdays';
  }
  if (selectedIndices.length == 2 &&
      selectedIndices.contains(5) &&
      selectedIndices.contains(6)) {
    return 'Weekends';
  }
  return selectedIndices
      .map((i) => formatHabitWeekdayShort(context, i))
      .join(', ');
}

/// Formats a habit's numeric progress against its target.
String formatHabitProgress(
  BuildContext context,
  Habit habit,
  int currentValue,
) {
  final unit = habit.goalUnit.trim().isNotEmpty
      ? habit.goalUnit.trim()
      : (habit.goalType == HabitGoalType.duration ? 'min' : '');
  return context.locale
      .habit_progress_label(currentValue, habit.goalTarget, unit)
      .trim();
}

/// Computes the quick-increment step for count/duration habits.
int quickIncrementStep(Habit habit) {
  if (habit.goalType == HabitGoalType.duration) {
    return habit.goalTarget >= 15 ? 5 : 1;
  }
  return 1;
}

/// Computes completion rate (0.0..1.0) over scheduled days from creation (or
/// earliest log, if earlier) through [referenceDate] (defaults to today).
double computeHabitCompletionRate(
  Habit habit,
  Map<DateTime, HabitLog>? logs, {
  DateTime? referenceDate,
}) {
  if (!habit.scheduledDays.contains(true)) return 0.0;

  final today = (referenceDate ?? DateTime.now()).dateOnly;
  var start = habit.createdAt.dateOnly;
  if (logs != null && logs.isNotEmpty) {
    for (final date in logs.keys) {
      final d = date.dateOnly;
      if (d.isBefore(start)) start = d;
    }
  }
  if (start.isAfter(today)) {
    start = today;
  }

  int scheduledCount = 0;
  int completedCount = 0;

  var cursor = start;
  while (!cursor.isAfter(today)) {
    if (HabitStreakUtils.isScheduledOn(habit.scheduledDays, cursor)) {
      scheduledCount++;
      if (logs?[cursor]?.isCompleted ?? false) {
        completedCount++;
      }
    }
    cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
  }

  if (scheduledCount == 0) return 0.0;
  return (completedCount / scheduledCount).clamp(0.0, 1.0);
}

/// Returns total number of completed days for a habit's logs.
int computeTotalCompletions(Map<DateTime, HabitLog>? logs) {
  if (logs == null) return 0;
  return logs.values.where((log) => log.isCompleted).length;
}
