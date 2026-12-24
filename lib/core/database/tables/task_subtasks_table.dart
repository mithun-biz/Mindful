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
import 'package:mindful/core/database/tables/tasks_table.dart';

@DataClassName("TaskSubtask")
class TaskSubtasksTable extends Table {
  @override
  String get tableName => 'task_subtasks_table';

  /// Unique ID for the subtask
  IntColumn get id => integer().autoIncrement()();

  /// Foreign key referencing [TasksTable.id]
  IntColumn get taskId => integer()
      .references(TasksTable, #id, onDelete: KeyAction.cascade)();

  /// Title of the subtask
  TextColumn get title => text()();

  /// Whether the subtask is completed
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();

  /// Manual display sort order within the parent task
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}
