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
import 'package:mindful/core/enums/note_type.dart';

@DataClassName("NoteItem")
class NotesTable extends Table {
  @override
  String get tableName => 'notes_table';

  /// Unique ID for the note
  IntColumn get id => integer().autoIncrement()();

  /// Optional title of the note
  TextColumn get title => text().withDefault(const Constant(''))();

  /// Type of note (text, checklist, or drawing)
  IntColumn get noteType =>
      intEnum<NoteType>().withDefault(Constant(NoteType.text.index))();

  /// Plain text body for text notes
  TextColumn get content => text().withDefault(const Constant(''))();

  /// JSON-encoded list of checklist items
  TextColumn get checklistJson => text().withDefault(const Constant('[]'))();

  /// Optional JSON-encoded vector ink document for drawing notes
  TextColumn get drawingJson => text().nullable()();

  /// Whether the note is pinned to the top
  BoolColumn get isPinned => boolean().withDefault(const Constant(false))();

  /// Optional background tint hex color (e.g. '#FFF3E0')
  TextColumn get colorHex => text().nullable()();

  /// Timestamp when the note was created
  DateTimeColumn get createdAt => dateTime().withDefault(currentDateAndTime)();

  /// Timestamp when the note was last modified
  DateTimeColumn get updatedAt => dateTime().withDefault(currentDateAndTime)();
}
