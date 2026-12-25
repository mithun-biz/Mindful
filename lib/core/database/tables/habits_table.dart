/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:mindful/core/database/converters/bool_list_converter.dart';
import 'package:mindful/core/enums/habit_goal_type.dart';

@DataClassName("Habit")
class HabitsTable extends Table {
  @override
  String get tableName => 'habits_table';

  /// Unique ID for the habit
  IntColumn get id => integer().autoIncrement()();

  /// Display name of the habit
  TextColumn get name => text()();

  /// Optional description or motivation for the habit
  TextColumn get description => text().withDefault(const Constant(''))();

  /// Index of the icon used to represent this habit
  IntColumn get iconIndex => integer().withDefault(const Constant(0))();

  /// Accent color hex string (e.g. '#6750A4')
  TextColumn get colorHex => text().withDefault(const Constant('#6750A4'))();

  /// Days of the week this habit is scheduled (Mon=0 .. Sun=6)
  TextColumn get scheduledDays =>
      text().map(const BoolListConverter()).withDefault(
            Constant(
              jsonEncode([true, true, true, true, true, true, true]),
            ),
          )();

  /// Measurement type for the daily goal
  IntColumn get goalType => intEnum<HabitGoalType>()
      .withDefault(Constant(HabitGoalType.check.index))();

  /// Numeric target for the daily goal (1 for check habits)
  IntColumn get goalTarget => integer().withDefault(const Constant(1))();

  /// Optional unit label for count/duration goals (e.g. 'pages', 'min')
  TextColumn get goalUnit => text().withDefault(const Constant(''))();

  /// JSON-encoded List<int> of reminder times in minutes since midnight
  TextColumn get reminderTimesJson =>
      text().withDefault(const Constant('[]'))();

  /// Whether the habit is archived (hidden from active tracking & reminders)
  BoolColumn get isArchived => boolean().withDefault(const Constant(false))();

  /// Timestamp when the habit was created
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Manual display sort order
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
}
