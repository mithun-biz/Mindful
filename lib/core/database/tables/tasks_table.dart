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
import 'package:mindful/core/enums/task_priority.dart';

@DataClassName("TaskItem")
class TasksTable extends Table {
  @override
  String get tableName => 'tasks_table';

  /// Unique ID for the task
  IntColumn get id => integer().autoIncrement()();

  /// Title of the task
  TextColumn get title => text()();

  /// Optional notes or details for the task
  TextColumn get notes => text().withDefault(const Constant(''))();

  /// Optional due date/time for the task
  DateTimeColumn get dueDate => dateTime().nullable()();

  /// Task priority level
  IntColumn get priority => intEnum<TaskPriority>()
      .withDefault(Constant(TaskPriority.medium.index))();

  /// Whether the task is completed
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();

  /// Timestamp when the task was completed, if completed
  DateTimeColumn get completedAt => dateTime().nullable()();

  /// Timestamp when the task was created
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Manual display sort order
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}
