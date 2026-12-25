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
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/services/drift_db_service.dart';

/// View filter for the Tasks & Todos screen.
enum TaskFilter {
  today,
  upcoming,
  completed,
  all,
}

/// Immutable state snapshot for tasks and subtasks.
class TasksState {
  final List<TaskItem> tasks;
  final Map<int, List<TaskSubtask>> subtasksByTask;
  final TaskFilter filter;
  final bool isLoading;

  const TasksState({
    this.tasks = const [],
    this.subtasksByTask = const {},
    this.filter = TaskFilter.today,
    this.isLoading = true,
  });

  TasksState copyWith({
    List<TaskItem>? tasks,
    Map<int, List<TaskSubtask>>? subtasksByTask,
    TaskFilter? filter,
    bool? isLoading,
  }) {
    return TasksState(
      tasks: tasks ?? this.tasks,
      subtasksByTask: subtasksByTask ?? this.subtasksByTask,
      filter: filter ?? this.filter,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  /// Returns subtasks associated with [taskId].
  List<TaskSubtask> subtasksFor(int taskId) =>
      subtasksByTask[taskId] ?? const [];

  /// Number of incomplete tasks.
  int get pendingCount => tasks.where((t) => !t.isCompleted).length;

  /// Number of completed tasks.
  int get completedCount => tasks.where((t) => t.isCompleted).length;

  /// Number of incomplete tasks due today or overdue.
  int get dueTodayCount {
    final endOfToday = DateTime.now().endOfDay;
    return tasks
        .where(
          (t) =>
              !t.isCompleted &&
              t.dueDate != null &&
              t.dueDate!.isBefore(endOfToday),
        )
        .length;
  }

  /// Filtered and sorted task list for the active [filter].
  List<TaskItem> get filteredTasks {
    final endOfToday = DateTime.now().endOfDay;

    final matched = tasks.where((task) {
      switch (filter) {
        case TaskFilter.today:
          return !task.isCompleted &&
              task.dueDate != null &&
              task.dueDate!.isBefore(endOfToday);
        case TaskFilter.upcoming:
          return !task.isCompleted &&
              (task.dueDate == null || !task.dueDate!.isBefore(endOfToday));
        case TaskFilter.completed:
          return task.isCompleted;
        case TaskFilter.all:
          return true;
      }
    }).toList();

    matched.sort((a, b) {
      if (a.isCompleted != b.isCompleted) {
        return a.isCompleted ? 1 : -1;
      }
      if (a.isCompleted && b.isCompleted) {
        final aDone = a.completedAt ?? a.createdAt;
        final bDone = b.completedAt ?? b.createdAt;
        return bDone.compareTo(aDone);
      }
      final priorityCmp = b.priority.index.compareTo(a.priority.index);
      if (priorityCmp != 0) return priorityCmp;

      if (a.dueDate != null && b.dueDate != null) {
        final dueCmp = a.dueDate!.compareTo(b.dueDate!);
        if (dueCmp != 0) return dueCmp;
      } else if (a.dueDate != null) {
        return -1;
      } else if (b.dueDate != null) {
        return 1;
      }

      final sortCmp = a.sortOrder.compareTo(b.sortOrder);
      if (sortCmp != 0) return sortCmp;
      return b.id.compareTo(a.id);
    });

    return matched;
  }
}

/// Riverpod provider managing tasks, subtasks, and filtering.
final tasksProvider = StateNotifierProvider<TasksNotifier, TasksState>(
  (ref) => TasksNotifier(),
);

class TasksNotifier extends StateNotifier<TasksState> {
  TasksNotifier() : super(const TasksState()) {
    refreshFromDb();
  }

  DynamicRecordsDao get _dao => DriftDbService.instance.driftDb.dynamicRecordsDao;

  /// Reloads all tasks and subtasks from Drift.
  Future<void> refreshFromDb() async {
    final tasks = await _dao.fetchTasks();
    final subtasks = await _dao.fetchAllSubtasks();
    final grouped = <int, List<TaskSubtask>>{};
    for (final sub in subtasks) {
      grouped.putIfAbsent(sub.taskId, () => []).add(sub);
    }

    state = state.copyWith(
      tasks: tasks,
      subtasksByTask: grouped,
      isLoading: false,
    );
  }

  /// Changes the active task filter tab.
  void setFilter(TaskFilter filter) {
    state = state.copyWith(filter: filter);
  }

  /// Creates a new task and optional initial subtasks.
  Future<TaskItem> createTask({
    required String title,
    String notes = '',
    DateTime? dueDate,
    TaskPriority priority = TaskPriority.medium,
    List<String> subtaskTitles = const [],
  }) async {
    final nextSortOrder = state.tasks.isEmpty
        ? 0
        : state.tasks
                .map((t) => t.sortOrder)
                .reduce((a, b) => a > b ? a : b) +
            1;

    final task = await _dao.insertTask(
      TasksTableCompanion.insert(
        title: title.trim(),
        notes: Value(notes.trim()),
        dueDate: Value(dueDate),
        priority: Value(priority),
        isCompleted: const Value(false),
        completedAt: const Value(null),
        createdAt: Value(DateTime.now()),
        sortOrder: Value(nextSortOrder),
      ),
    );

    final createdSubtasks = <TaskSubtask>[];
    for (var i = 0; i < subtaskTitles.length; i++) {
      final trimmed = subtaskTitles[i].trim();
      if (trimmed.isEmpty) continue;
      final sub = await _dao.insertSubtask(
        TaskSubtasksTableCompanion.insert(
          taskId: task.id,
          title: trimmed,
          isCompleted: const Value(false),
          sortOrder: Value(i),
        ),
      );
      createdSubtasks.add(sub);
    }

    final updatedSubtasks =
        Map<int, List<TaskSubtask>>.from(state.subtasksByTask);
    if (createdSubtasks.isNotEmpty) {
      updatedSubtasks[task.id] = createdSubtasks;
    }

    state = state.copyWith(
      tasks: [task, ...state.tasks],
      subtasksByTask: updatedSubtasks,
    );
    return task;
  }

  /// Updates an existing task.
  Future<void> updateTask(TaskItem task) async {
    await _dao.updateTask(task);
    state = state.copyWith(
      tasks: [
        for (final existing in state.tasks)
          existing.id == task.id ? task : existing,
      ],
    );
  }

  /// Toggles completion status for a task.
  Future<void> toggleTaskCompleted(int id) async {
    final existing = state.tasks.where((t) => t.id == id).firstOrNull;
    if (existing == null) return;
    await setTaskCompleted(id, !existing.isCompleted);
  }

  /// Explicitly sets completion status for a task.
  Future<void> setTaskCompleted(int id, bool isCompleted) async {
    final completedAt = isCompleted ? DateTime.now() : null;
    await _dao.setTaskCompleted(id, isCompleted);
    state = state.copyWith(
      tasks: [
        for (final t in state.tasks)
          t.id == id
              ? t.copyWith(
                  isCompleted: isCompleted,
                  completedAt: Value(completedAt),
                )
              : t,
      ],
    );
  }

  /// Deletes a task and its subtasks.
  Future<void> deleteTask(int id) async {
    await _dao.removeTaskById(id);
    final updatedSubtasks =
        Map<int, List<TaskSubtask>>.from(state.subtasksByTask)..remove(id);
    state = state.copyWith(
      tasks: state.tasks.where((t) => t.id != id).toList(growable: false),
      subtasksByTask: updatedSubtasks,
    );
  }

  /// Restores a previously deleted task (and optional subtasks) for undo support.
  Future<TaskItem> restoreTask(
    TaskItem task, {
    List<TaskSubtask> subtasks = const [],
  }) async {
    final restored = await _dao.insertTask(
      TasksTableCompanion.insert(
        title: task.title,
        notes: Value(task.notes),
        dueDate: Value(task.dueDate),
        priority: Value(task.priority),
        isCompleted: Value(task.isCompleted),
        completedAt: Value(task.completedAt),
        createdAt: Value(task.createdAt),
        sortOrder: Value(task.sortOrder),
      ),
    );

    final restoredSubs = <TaskSubtask>[];
    for (final sub in subtasks) {
      final created = await _dao.insertSubtask(
        TaskSubtasksTableCompanion.insert(
          taskId: restored.id,
          title: sub.title,
          isCompleted: Value(sub.isCompleted),
          sortOrder: Value(sub.sortOrder),
        ),
      );
      restoredSubs.add(created);
    }

    final updatedSubtasks =
        Map<int, List<TaskSubtask>>.from(state.subtasksByTask);
    if (restoredSubs.isNotEmpty) {
      updatedSubtasks[restored.id] = restoredSubs;
    }

    state = state.copyWith(
      tasks: [restored, ...state.tasks],
      subtasksByTask: updatedSubtasks,
    );
    return restored;
  }

  /// Adds a new subtask under [taskId].
  Future<TaskSubtask> addSubtask({
    required int taskId,
    required String title,
  }) async {
    final existing = state.subtasksFor(taskId);
    final nextSortOrder = existing.isEmpty
        ? 0
        : existing.map((s) => s.sortOrder).reduce((a, b) => a > b ? a : b) + 1;

    final sub = await _dao.insertSubtask(
      TaskSubtasksTableCompanion.insert(
        taskId: taskId,
        title: title.trim(),
        isCompleted: const Value(false),
        sortOrder: Value(nextSortOrder),
      ),
    );

    final updated = Map<int, List<TaskSubtask>>.from(state.subtasksByTask);
    updated[taskId] = [...existing, sub];
    state = state.copyWith(subtasksByTask: updated);
    return sub;
  }

  /// Toggles completion status of a subtask.
  Future<void> toggleSubtaskCompleted(int subtaskId, int taskId) async {
    final list = state.subtasksFor(taskId);
    final target = list.where((s) => s.id == subtaskId).firstOrNull;
    if (target == null) return;

    final nextCompleted = !target.isCompleted;
    await _dao.setSubtaskCompleted(subtaskId, nextCompleted);
    final updated = Map<int, List<TaskSubtask>>.from(state.subtasksByTask);
    updated[taskId] = [
      for (final s in list)
        s.id == subtaskId ? s.copyWith(isCompleted: nextCompleted) : s,
    ];
    state = state.copyWith(subtasksByTask: updated);
  }

  /// Updates an existing subtask.
  Future<void> updateSubtask(TaskSubtask subtask) async {
    await _dao.updateSubtask(subtask);
    final list = state.subtasksFor(subtask.taskId);
    final updated = Map<int, List<TaskSubtask>>.from(state.subtasksByTask);
    updated[subtask.taskId] = [
      for (final s in list) s.id == subtask.id ? subtask : s,
    ];
    state = state.copyWith(subtasksByTask: updated);
  }

  /// Deletes a subtask from [taskId].
  Future<void> deleteSubtask(int subtaskId, int taskId) async {
    await _dao.removeSubtaskById(subtaskId);
    final list = state.subtasksFor(taskId);
    final updated = Map<int, List<TaskSubtask>>.from(state.subtasksByTask);
    updated[taskId] = list.where((s) => s.id != subtaskId).toList();
    state = state.copyWith(subtasksByTask: updated);
  }
}
