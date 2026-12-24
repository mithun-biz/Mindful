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
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/services/drift_db_service.dart';

/// Immutable state snapshot for notes, checklists, and vector ink drawings.
class NotesState {
  final List<NoteItem> notes;
  final NoteType? typeFilter;
  final String searchQuery;
  final bool isLoading;

  const NotesState({
    this.notes = const [],
    this.typeFilter,
    this.searchQuery = '',
    this.isLoading = true,
  });

  NotesState copyWith({
    List<NoteItem>? notes,
    NoteType? Function()? typeFilter,
    String? searchQuery,
    bool? isLoading,
  }) {
    return NotesState(
      notes: notes ?? this.notes,
      typeFilter: typeFilter != null ? typeFilter() : this.typeFilter,
      searchQuery: searchQuery ?? this.searchQuery,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  /// Total number of saved notes.
  int get totalCount => notes.length;

  /// Notes matching the active [typeFilter] and [searchQuery], pinned first.
  List<NoteItem> get filteredNotes {
    final query = searchQuery.trim().toLowerCase();
    final filtered = notes.where((note) {
      if (typeFilter != null && note.noteType != typeFilter) {
        return false;
      }
      if (query.isNotEmpty) {
        final inTitle = note.title.toLowerCase().contains(query);
        final inContent = note.content.toLowerCase().contains(query);
        final inChecklist = note.checklistJson.toLowerCase().contains(query);
        if (!inTitle && !inContent && !inChecklist) {
          return false;
        }
      }
      return true;
    }).toList();

    filtered.sort((a, b) {
      if (a.isPinned != b.isPinned) {
        return a.isPinned ? -1 : 1;
      }
      final updatedCmp = b.updatedAt.compareTo(a.updatedAt);
      if (updatedCmp != 0) return updatedCmp;
      return b.id.compareTo(a.id);
    });

    return filtered;
  }

  /// Pinned subset of [filteredNotes].
  List<NoteItem> get pinnedNotes =>
      filteredNotes.where((n) => n.isPinned).toList(growable: false);

  /// Unpinned subset of [filteredNotes].
  List<NoteItem> get unpinnedNotes =>
      filteredNotes.where((n) => !n.isPinned).toList(growable: false);
}

/// Riverpod provider managing notes CRUD, pinning, search, and type filtering.
final notesProvider = StateNotifierProvider<NotesNotifier, NotesState>(
  (ref) => NotesNotifier(),
);

class NotesNotifier extends StateNotifier<NotesState> {
  NotesNotifier() : super(const NotesState()) {
    refreshFromDb();
  }

  DynamicRecordsDao get _dao => DriftDbService.instance.driftDb.dynamicRecordsDao;

  /// Reloads all notes from Drift.
  Future<void> refreshFromDb() async {
    final notes = await _dao.fetchNotes();
    state = state.copyWith(notes: notes, isLoading: false);
  }

  /// Updates the active note type filter (`null` shows all note types).
  void setTypeFilter(NoteType? type) {
    state = state.copyWith(typeFilter: () => type);
  }

  /// Updates the active search query.
  void setSearchQuery(String query) {
    state = state.copyWith(searchQuery: query);
  }

  /// Creates a new note and prepends it to state.
  Future<NoteItem> createNote({
    String title = '',
    NoteType noteType = NoteType.text,
    String content = '',
    String checklistJson = '[]',
    String? drawingJson,
    bool isPinned = false,
    String? colorHex,
  }) async {
    final now = DateTime.now();
    final created = await _dao.insertNote(
      NotesTableCompanion.insert(
        title: Value(title),
        noteType: Value(noteType),
        content: Value(content),
        checklistJson: Value(checklistJson),
        drawingJson: Value(drawingJson),
        isPinned: Value(isPinned),
        colorHex: Value(colorHex),
        createdAt: Value(now),
        updatedAt: Value(now),
      ),
    );

    state = state.copyWith(notes: [created, ...state.notes]);
    return created;
  }

  /// Updates an existing note and refreshes its `updatedAt` timestamp.
  Future<NoteItem> updateNote(NoteItem note) async {
    final stamped = note.copyWith(updatedAt: DateTime.now());
    await _dao.updateNote(stamped);
    state = state.copyWith(
      notes: [
        for (final existing in state.notes)
          existing.id == stamped.id ? stamped : existing,
      ],
    );
    return stamped;
  }

  /// Toggles pinned status for a note.
  Future<void> togglePinned(int id) async {
    final existing = state.notes.where((n) => n.id == id).firstOrNull;
    if (existing == null) return;
    final nextPinned = !existing.isPinned;
    await _dao.setNotePinned(id, nextPinned);
    state = state.copyWith(
      notes: [
        for (final n in state.notes)
          n.id == id ? n.copyWith(isPinned: nextPinned) : n,
      ],
    );
  }

  /// Deletes a note by [id].
  Future<void> deleteNote(int id) async {
    await _dao.removeNoteById(id);
    state = state.copyWith(
      notes: state.notes.where((n) => n.id != id).toList(growable: false),
    );
  }

  /// Restores a previously deleted note for undo support.
  Future<NoteItem> restoreNote(NoteItem note) async {
    final restored = await _dao.insertNote(
      NotesTableCompanion.insert(
        title: Value(note.title),
        noteType: Value(note.noteType),
        content: Value(note.content),
        checklistJson: Value(note.checklistJson),
        drawingJson: Value(note.drawingJson),
        isPinned: Value(note.isPinned),
        colorHex: Value(note.colorHex),
        createdAt: Value(note.createdAt),
        updatedAt: Value(note.updatedAt),
      ),
    );
    state = state.copyWith(notes: [restored, ...state.notes]);
    return restored;
  }
}
