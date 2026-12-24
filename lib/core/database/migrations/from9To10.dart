// ignore_for_file: file_names

import 'package:drift/drift.dart';
import 'package:mindful/core/database/schemas/schema_versions.dart';
import 'package:mindful/core/utils/db_utils.dart';

Future<void> from9To10(Migrator m, Schema10 schema) async => await runSafe(
      "Migration(9 to 10)",
      () async {
        /// Add glance card customization columns to [MindfulSettingsTable]
        await m.addColumn(
          schema.mindfulSettingsTable,
          schema.mindfulSettingsTable.glanceCardOrder,
        );
        await m.addColumn(
          schema.mindfulSettingsTable,
          schema.mindfulSettingsTable.hiddenGlanceCards,
        );

        /// Create productivity suite tables
        await m.createTable(schema.habitsTable);
        await m.createTable(schema.habitLogsTable);
        await m.createTable(schema.tasksTable);
        await m.createTable(schema.taskSubtasksTable);
        await m.createTable(schema.notesTable);
      },
    );
