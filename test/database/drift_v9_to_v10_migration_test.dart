/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/database/schemas/schema_versions.dart';
import 'package:mindful/core/enums/app_theme_mode.dart';
import 'package:mindful/core/enums/default_home_tab.dart';
import 'package:mindful/core/enums/glance_card_type.dart';
import 'package:mindful/core/enums/habit_goal_type.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/enums/task_priority.dart';
import 'package:sqlite3/sqlite3.dart';

/// Minimal [GeneratedDatabase] shell exposing a versioned schema snapshot's
/// entities so [SchemaVerifier] can instantiate v9 and validate v10 directly
/// from `schema_versions.dart`.
class _VersionedSchemaDb extends GeneratedDatabase {
  _VersionedSchemaDb(
    super.executor, {
    required this.schemaVersion,
    required List<DatabaseSchemaEntity> Function(GeneratedDatabase) builder,
  }) : _builder = builder;

  @override
  final int schemaVersion;

  final List<DatabaseSchemaEntity> Function(GeneratedDatabase) _builder;

  @override
  late final List<DatabaseSchemaEntity> allSchemaEntities = _builder(this);

  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
}

class GeneratedHelper implements SchemaInstantiationHelper {
  @override
  GeneratedDatabase databaseForVersion(QueryExecutor db, int version) {
    switch (version) {
      case 9:
        return _VersionedSchemaDb(
          db,
          schemaVersion: 9,
          builder: (d) => Schema9(database: d).entities,
        );
      case 10:
        return _VersionedSchemaDb(
          db,
          schemaVersion: 10,
          builder: (d) => Schema10(database: d).entities,
        );
      default:
        throw MissingSchemaException(version, const [9, 10]);
    }
  }
}

void main() {
  late SchemaVerifier verifier;

  setUpAll(() {
    verifier = SchemaVerifier(GeneratedHelper());
  });

  group('Drift migration v9 -> v10', () {
    test('preserves mindful_settings_table row with new glance card defaults',
        () async {
      final schema = await verifier.schemaAt(9);
      final emergencyEpochSecs =
          DateTime(2026, 5, 10, 8, 30).millisecondsSinceEpoch ~/ 1000;

      schema.rawDatabase.execute(
        '''
        INSERT INTO mindful_settings_table (
          id,
          theme_mode,
          accent_color,
          username,
          locale_code,
          use_amoled_dark,
          use_dynamic_colors,
          default_home_tab,
          usage_history_weeks,
          left_emergency_passes,
          last_emergency_used,
          is_onboarding_done,
          app_version
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''',
        [
          0,
          AppThemeMode.dark.index,
          'Teal',
          'MindfulTester',
          'en',
          1,
          1,
          DefaultHomeTab.statistics.index,
          8,
          2,
          emergencyEpochSecs,
          1,
          '1.2.0',
        ],
      );

      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);

      await verifier.migrateAndValidate(db, 10);

      final settings = await db.uniqueRecordsDao.loadMindfulSettings();
      expect(settings.id, 0);
      expect(settings.themeMode, AppThemeMode.dark);
      expect(settings.accentColor, 'Teal');
      expect(settings.username, 'MindfulTester');
      expect(settings.localeCode, 'en');
      expect(settings.useAmoledDark, isTrue);
      expect(settings.useDynamicColors, isTrue);
      expect(settings.defaultHomeTab, DefaultHomeTab.statistics);
      expect(settings.usageHistoryWeeks, 8);
      expect(settings.leftEmergencyPasses, 2);
      expect(settings.isOnboardingDone, isTrue);
      expect(settings.appVersion, '1.2.0');
      expect(settings.glanceCardOrder, GlanceCardType.defaultKeys);
      expect(settings.hiddenGlanceCards, isEmpty);
    });

    test('supports CRUD, unique constraint, and child cleanup across 5 tables',
        () async {
      final schema = await verifier.schemaAt(9);
      final db = AppDatabase(schema.newConnection());
      addTearDown(db.close);

      await verifier.migrateAndValidate(db, 10);
      final dao = db.dynamicRecordsDao;

      // -----------------------------------------------------------------------
      // Habits & HabitLogs
      // -----------------------------------------------------------------------
      final habitA = await dao.insertHabit(
        HabitsTableCompanion.insert(
          name: 'Read',
          description: const Value('Read 20 pages'),
          goalType: const Value(HabitGoalType.count),
          goalTarget: const Value(20),
          goalUnit: const Value('pages'),
          reminderTimesJson: const Value('[480,1260]'),
          sortOrder: const Value(1),
        ),
      );
      final habitB = await dao.insertHabit(
        HabitsTableCompanion.insert(
          name: 'Meditate',
          sortOrder: const Value(0),
        ),
      );

      final fetchedHabits = await dao.fetchHabits();
      expect(fetchedHabits.map((h) => h.id), [habitB.id, habitA.id]);

      final updatedA = habitA.copyWith(name: 'Read Books');
      expect(await dao.updateHabit(updatedA), isTrue);
      expect((await dao.fetchHabitById(habitA.id))?.name, 'Read Books');

      await dao.reorderHabits([habitA.id, habitB.id]);
      expect(
        (await dao.fetchHabits()).map((h) => h.id),
        [habitA.id, habitB.id],
      );

      await dao.setHabitArchived(habitB.id, true);
      expect((await dao.fetchHabits()).map((h) => h.id), [habitA.id]);
      expect(
        (await dao.fetchHabits(includeArchived: true)).map((h) => h.id),
        [habitA.id, habitB.id],
      );

      final day1WithTime = DateTime(2026, 12, 20, 14, 45);
      final day1Only = DateTime(2026, 12, 20);
      final day2Only = DateTime(2026, 12, 21);

      final log1 = await dao.upsertHabitLog(
        habitId: habitA.id,
        date: day1WithTime,
        value: 10,
        isCompleted: false,
      );
      expect(log1.value, 10);
      expect(log1.isCompleted, isFalse);

      // Idempotent upsert on the same (habit_id, date) updates in place.
      final log1Updated = await dao.upsertHabitLog(
        habitId: habitA.id,
        date: day1Only,
        value: 20,
        isCompleted: true,
      );
      expect(log1Updated.id, log1.id);
      expect(log1Updated.value, 20);
      expect(log1Updated.isCompleted, isTrue);

      await dao.upsertHabitLog(
        habitId: habitA.id,
        date: day2Only,
        value: 25,
        isCompleted: true,
      );
      await dao.upsertHabitLog(
        habitId: habitB.id,
        date: day1Only,
        value: 1,
        isCompleted: true,
      );

      final logsForA = await dao.fetchHabitLogsForHabit(habitA.id);
      expect(logsForA, hasLength(2));
      expect(
        await dao.fetchHabitLogsForHabit(habitA.id, from: day2Only),
        hasLength(1),
      );
      expect(
        await dao.fetchHabitLogsForRange(start: day1Only, end: day2Only),
        hasLength(3),
      );
      expect(await dao.fetchHabitLogsForDate(day1Only), hasLength(2));
      expect(
        (await dao.fetchHabitLog(habitId: habitA.id, date: day1Only))?.value,
        20,
      );

      // Direct duplicate insert must violate UNIQUE(habit_id, date).
      await expectLater(
        db.into(db.habitLogsTable).insert(
              HabitLogsTableCompanion.insert(
                habitId: habitA.id,
                date: day1Only,
                value: const Value(99),
                isCompleted: const Value(true),
              ),
            ),
        throwsA(isA<SqliteException>()),
      );

      // Remove a single log.
      expect(await dao.removeHabitLog(habitId: habitA.id, date: day2Only), 1);
      expect(await dao.fetchHabitLogsForHabit(habitA.id), hasLength(1));

      // Deleting a habit removes its child logs without affecting other habits.
      expect(await dao.removeHabitById(habitA.id), 1);
      expect(await dao.fetchHabitById(habitA.id), isNull);
      expect(await dao.fetchHabitLogsForHabit(habitA.id), isEmpty);
      expect(await dao.fetchHabitLogsForHabit(habitB.id), hasLength(1));

      // -----------------------------------------------------------------------
      // Tasks & TaskSubtasks
      // -----------------------------------------------------------------------
      final task1 = await dao.insertTask(
        TasksTableCompanion.insert(
          title: 'Ship release',
          notes: const Value('Double-check migration'),
          dueDate: Value(DateTime(2026, 12, 24)),
          priority: const Value(TaskPriority.high),
        ),
      );
      final task2 = await dao.insertTask(
        TasksTableCompanion.insert(title: 'Write changelog'),
      );

      expect(await dao.fetchTasks(), hasLength(2));
      expect(
        await dao.updateTask(task1.copyWith(title: 'Ship v1.3 release')),
        isTrue,
      );
      expect((await dao.fetchTaskById(task1.id))?.title, 'Ship v1.3 release');

      await dao.setTaskCompleted(task1.id, true);
      final completedTask1 = await dao.fetchTaskById(task1.id);
      expect(completedTask1?.isCompleted, isTrue);
      expect(completedTask1?.completedAt, isNotNull);
      expect(await dao.fetchTasks(isCompleted: true), hasLength(1));
      expect(await dao.fetchTasks(isCompleted: false), hasLength(1));

      await dao.setTaskCompleted(task1.id, false);
      expect((await dao.fetchTaskById(task1.id))?.completedAt, isNull);

      final sub1 = await dao.insertSubtask(
        TaskSubtasksTableCompanion.insert(
          taskId: task1.id,
          title: 'Run tests',
          sortOrder: const Value(0),
        ),
      );
      final sub2 = await dao.insertSubtask(
        TaskSubtasksTableCompanion.insert(
          taskId: task1.id,
          title: 'Tag commit',
          sortOrder: const Value(1),
        ),
      );
      final subOther = await dao.insertSubtask(
        TaskSubtasksTableCompanion.insert(
          taskId: task2.id,
          title: 'Draft bullets',
        ),
      );

      expect(await dao.fetchAllSubtasks(), hasLength(3));
      expect(await dao.fetchSubtasksForTask(task1.id), hasLength(2));

      expect(await dao.updateSubtask(sub1.copyWith(title: 'Run all tests')),
          isTrue);
      await dao.setSubtaskCompleted(sub1.id, true);
      final subsAfterUpdate = await dao.fetchSubtasksForTask(task1.id);
      expect(subsAfterUpdate.first.title, 'Run all tests');
      expect(subsAfterUpdate.first.isCompleted, isTrue);

      expect(await dao.removeSubtaskById(sub2.id), 1);
      expect(await dao.fetchSubtasksForTask(task1.id), hasLength(1));

      // Deleting a task removes its child subtasks without touching others.
      expect(await dao.removeTaskById(task1.id), 1);
      expect(await dao.fetchTaskById(task1.id), isNull);
      expect(await dao.fetchSubtasksForTask(task1.id), isEmpty);
      expect(
        (await dao.fetchSubtasksForTask(task2.id)).map((s) => s.id),
        [subOther.id],
      );

      // -----------------------------------------------------------------------
      // Notes
      // -----------------------------------------------------------------------
      final textNote = await dao.insertNote(
        NotesTableCompanion.insert(
          title: const Value('Daily reflection'),
          noteType: const Value(NoteType.text),
          content: const Value('Stayed focused for 2 hours'),
        ),
      );
      final checklistNote = await dao.insertNote(
        NotesTableCompanion.insert(
          title: const Value('Groceries'),
          noteType: const Value(NoteType.checklist),
          checklistJson: const Value(
            '[{"id":"1","text":"Matcha tea","isChecked":false}]',
          ),
          isPinned: const Value(true),
        ),
      );
      final drawingNote = await dao.insertNote(
        NotesTableCompanion.insert(
          title: const Value('Sketch'),
          noteType: const Value(NoteType.drawing),
          drawingJson: const Value(
            '{"version":1,"canvasWidth":1000,"canvasHeight":1400,"strokes":[]}',
          ),
          colorHex: const Value('#FFF3E0'),
        ),
      );

      final allNotes = await dao.fetchNotes();
      expect(allNotes, hasLength(3));
      expect(allNotes.first.id, checklistNote.id);

      expect(
        (await dao.fetchNotes(noteType: NoteType.drawing)).map((n) => n.id),
        [drawingNote.id],
      );
      expect(
        (await dao.fetchNotes(searchQuery: 'matcha')).map((n) => n.id),
        [checklistNote.id],
      );
      expect(
        (await dao.fetchNotes(searchQuery: 'focused')).map((n) => n.id),
        [textNote.id],
      );

      expect(
        await dao.updateNote(textNote.copyWith(title: 'Evening reflection')),
        isTrue,
      );
      expect(
        (await dao.fetchNoteById(textNote.id))?.title,
        'Evening reflection',
      );

      await dao.setNotePinned(textNote.id, true);
      expect((await dao.fetchNoteById(textNote.id))?.isPinned, isTrue);

      expect(await dao.removeNoteById(drawingNote.id), 1);
      expect(await dao.fetchNoteById(drawingNote.id), isNull);
    });
  });
}
