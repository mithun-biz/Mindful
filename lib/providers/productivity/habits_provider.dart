/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:drift/drift.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/database/daos/dynamic_records_dao.dart';
import 'package:mindful/core/enums/habit_goal_type.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/services/drift_db_service.dart';
import 'package:mindful/core/services/method_channel_service.dart';
import 'package:mindful/models/habit_model.dart';

/// Immutable state snapshot for habits and their daily completion logs.
class HabitsState {
  final List<Habit> habits;
  final Map<int, Map<DateTime, HabitLog>> logsByHabit;
  final bool isLoading;

  const HabitsState({
    this.habits = const [],
    this.logsByHabit = const {},
    this.isLoading = true,
  });

  HabitsState copyWith({
    List<Habit>? habits,
    Map<int, Map<DateTime, HabitLog>>? logsByHabit,
    bool? isLoading,
  }) {
    return HabitsState(
      habits: habits ?? this.habits,
      logsByHabit: logsByHabit ?? this.logsByHabit,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  /// Active (non-archived) habits.
  List<Habit> get activeHabits =>
      habits.where((h) => !h.isArchived).toList(growable: false);

  /// Archived habits.
  List<Habit> get archivedHabits =>
      habits.where((h) => h.isArchived).toList(growable: false);

  /// Returns the [HabitLog] for [habitId] on [date], if any.
  HabitLog? logFor(int habitId, DateTime date) =>
      logsByHabit[habitId]?[date.dateOnly];

  /// Returns whether [habitId] is marked completed on [date].
  bool isCompletedOn(int habitId, DateTime date) =>
      logFor(habitId, date)?.isCompleted ?? false;

  /// Returns the recorded numeric value for [habitId] on [date].
  int valueOn(int habitId, DateTime date) => logFor(habitId, date)?.value ?? 0;

  /// Returns the set of date-only days where [habitId] was completed.
  Set<DateTime> completedDatesFor(int habitId) {
    final logs = logsByHabit[habitId];
    if (logs == null) return const {};
    return {
      for (final entry in logs.entries)
        if (entry.value.isCompleted) entry.key,
    };
  }

  /// Calculates the active streak for [habit].
  int currentStreakFor(Habit habit, {DateTime? referenceDate}) =>
      HabitStreakUtils.calculateCurrentStreak(
        scheduledDays: habit.scheduledDays,
        completedDates: completedDatesFor(habit.id),
        referenceDate: referenceDate,
      );

  /// Calculates the longest historical streak for [habit].
  int bestStreakFor(Habit habit) => HabitStreakUtils.calculateBestStreak(
        scheduledDays: habit.scheduledDays,
        completedDates: completedDatesFor(habit.id),
      );

  /// Count of active habits scheduled for [referenceDate] (defaults to today).
  int scheduledTodayCount({DateTime? referenceDate}) {
    final day = (referenceDate ?? DateTime.now()).dateOnly;
    return activeHabits
        .where((h) => HabitStreakUtils.isScheduledOn(h.scheduledDays, day))
        .length;
  }

  /// Count of active habits completed on [referenceDate] (defaults to today).
  int completedTodayCount({DateTime? referenceDate}) {
    final day = (referenceDate ?? DateTime.now()).dateOnly;
    return activeHabits
        .where((h) =>
            HabitStreakUtils.isScheduledOn(h.scheduledDays, day) &&
            isCompletedOn(h.id, day))
        .length;
  }
}

/// Riverpod provider managing habits, completion logs, and native reminders.
final habitsProvider = StateNotifierProvider<HabitsNotifier, HabitsState>(
  (ref) => HabitsNotifier(),
);

class HabitsNotifier extends StateNotifier<HabitsState> {
  HabitsNotifier() : super(const HabitsState()) {
    refreshFromDb();
  }

  DynamicRecordsDao get _dao => DriftDbService.instance.driftDb.dynamicRecordsDao;

  /// Reloads all habits and recent logs from Drift.
  ///
  /// Safe to call on app resume so changes written natively (e.g. notification
  /// "Mark Done" action) appear immediately in Flutter UI.
  Future<void> refreshFromDb() async {
    final habits = await _dao.fetchHabits(includeArchived: true);
    final now = DateTime.now().dateOnly;
    final start = DateTime(now.year, now.month, now.day - 399);
    final logs = await _dao.fetchHabitLogsForRange(start: start, end: now);

    final map = <int, Map<DateTime, HabitLog>>{};
    for (final log in logs) {
      map.putIfAbsent(log.habitId, () => {})[log.date.dateOnly] = log;
    }

    state = state.copyWith(
      habits: habits,
      logsByHabit: map,
      isLoading: false,
    );
  }

  Future<void> _syncReminders() async {
    await MethodChannelService.instance.syncHabitReminders(state.activeHabits);
  }

  /// Creates a new habit and syncs native reminders.
  Future<Habit> createHabit({
    required String name,
    String description = '',
    int iconIndex = 0,
    String colorHex = '#6750A4',
    List<bool>? scheduledDays,
    HabitGoalType goalType = HabitGoalType.check,
    int goalTarget = 1,
    String goalUnit = '',
    List<int> reminderMinutes = const [],
  }) async {
    final nextSortOrder = state.habits.isEmpty
        ? 0
        : state.habits
                .map((h) => h.sortOrder)
                .reduce((a, b) => a > b ? a : b) +
            1;

    final days = (scheduledDays != null && scheduledDays.length == 7)
        ? scheduledDays
        : const [true, true, true, true, true, true, true];

    final effectiveTarget =
        goalType == HabitGoalType.check ? 1 : (goalTarget < 1 ? 1 : goalTarget);

    final habit = await _dao.insertHabit(
      HabitsTableCompanion.insert(
        name: name.trim(),
        description: Value(description.trim()),
        iconIndex: Value(iconIndex),
        colorHex: Value(colorHex),
        scheduledDays: Value(days),
        goalType: Value(goalType),
        goalTarget: Value(effectiveTarget),
        goalUnit: Value(goalUnit.trim()),
        reminderTimesJson:
            Value(HabitStreakUtils.encodeReminderTimes(reminderMinutes)),
        isArchived: const Value(false),
        createdAt: Value(DateTime.now()),
        sortOrder: Value(nextSortOrder),
      ),
    );

    state = state.copyWith(habits: [...state.habits, habit]);
    await _syncReminders();
    return habit;
  }

  /// Updates an existing habit and syncs native reminders.
  Future<void> updateHabit(Habit habit) async {
    await _dao.updateHabit(habit);
    state = state.copyWith(
      habits: [
        for (final existing in state.habits)
          existing.id == habit.id ? habit : existing,
      ],
    );
    await _syncReminders();
  }

  /// Archives or unarchives a habit and syncs native reminders.
  Future<void> archiveHabit(int id, {required bool isArchived}) async {
    await _dao.setHabitArchived(id, isArchived);
    state = state.copyWith(
      habits: [
        for (final h in state.habits)
          h.id == id ? h.copyWith(isArchived: isArchived) : h,
      ],
    );
    await _syncReminders();
  }

  /// Deletes a habit and its logs and syncs native reminders.
  Future<void> deleteHabit(int id) async {
    await _dao.removeHabitById(id);
    final updatedLogs = Map<int, Map<DateTime, HabitLog>>.from(state.logsByHabit)
      ..remove(id);
    state = state.copyWith(
      habits: state.habits.where((h) => h.id != id).toList(growable: false),
      logsByHabit: updatedLogs,
    );
    await _syncReminders();
  }

  /// Persists a custom order for habits.
  Future<void> reorderHabits(List<int> orderedIds) async {
    await _dao.reorderHabits(orderedIds);
    final orderIndex = {
      for (var i = 0; i < orderedIds.length; i++) orderedIds[i]: i,
    };
    final sorted = [
      for (final h in state.habits)
        orderIndex.containsKey(h.id)
            ? h.copyWith(sortOrder: orderIndex[h.id]!)
            : h,
    ]..sort((a, b) {
        final cmp = a.sortOrder.compareTo(b.sortOrder);
        return cmp != 0 ? cmp : a.id.compareTo(b.id);
      });
    state = state.copyWith(habits: sorted);
  }

  /// Toggles completion for [habitId] on [date] (defaults to today).
  Future<void> toggleHabitCompletion(int habitId, {DateTime? date}) async {
    final habit = state.habits.where((h) => h.id == habitId).firstOrNull;
    if (habit == null) return;

    final day = (date ?? DateTime.now()).dateOnly;
    final currentlyDone = state.isCompletedOn(habitId, day);
    final target = habit.goalTarget < 1 ? 1 : habit.goalTarget;
    final nextValue = currentlyDone ? 0 : target;
    await setHabitProgress(habitId, value: nextValue, date: day);
  }

  /// Increments (or decrements) progress for a count/duration habit.
  Future<void> incrementHabitProgress(
    int habitId, {
    int delta = 1,
    DateTime? date,
  }) async {
    final day = (date ?? DateTime.now()).dateOnly;
    final current = state.valueOn(habitId, day);
    final next = (current + delta).clamp(0, 100000);
    await setHabitProgress(habitId, value: next, date: day);
  }

  /// Sets the exact numeric progress [value] for [habitId] on [date].
  Future<void> setHabitProgress(
    int habitId, {
    required int value,
    DateTime? date,
  }) async {
    final habit = state.habits.where((h) => h.id == habitId).firstOrNull;
    if (habit == null) return;

    final day = (date ?? DateTime.now()).dateOnly;
    final sanitizedValue = value < 0 ? 0 : value;
    final target = habit.goalTarget < 1 ? 1 : habit.goalTarget;
    final completed = sanitizedValue >= target;

    final saved = await _dao.upsertHabitLog(
      habitId: habitId,
      date: day,
      value: sanitizedValue,
      isCompleted: completed,
    );

    final updatedLogs = Map<int, Map<DateTime, HabitLog>>.from(state.logsByHabit);
    final habitMap = Map<DateTime, HabitLog>.from(updatedLogs[habitId] ?? {});
    habitMap[day] = saved;
    updatedLogs[habitId] = habitMap;

    state = state.copyWith(logsByHabit: updatedLogs);
  }
}
