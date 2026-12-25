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
import 'package:mindful/core/database/tables/habits_table.dart';

@DataClassName("HabitLog")
class HabitLogsTable extends Table {
  @override
  String get tableName => 'habit_logs_table';

  /// Unique ID for the habit log entry
  IntColumn get id => integer().autoIncrement()();

  /// Foreign key referencing [HabitsTable.id]
  IntColumn get habitId => integer()
      .references(HabitsTable, #id, onDelete: KeyAction.cascade)();

  /// Date-only timestamp (local midnight) for this log entry
  DateTimeColumn get date => dateTime()();

  /// Recorded progress value for the day
  IntColumn get value => integer().withDefault(const Constant(0))();

  /// Whether the habit goal was completed on this date
  BoolColumn get isCompleted => boolean().withDefault(const Constant(false))();

  @override
  List<Set<Column>> get uniqueKeys => [
        {habitId, date},
      ];
}
