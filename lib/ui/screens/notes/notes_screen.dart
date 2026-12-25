/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/models/note_content_models.dart';
import 'package:mindful/providers/productivity/notes_provider.dart';
import 'package:mindful/ui/common/content_section_header.dart';
import 'package:mindful/ui/common/default_fab_button.dart';
import 'package:mindful/ui/common/empty_list_indicator.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/scaffold_shell.dart';
import 'package:mindful/ui/common/search_bar.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/screens/notes/note_editor_screen.dart';
import 'package:mindful/ui/screens/notes/vector_ink_canvas.dart';

/// Notes & Lists screen featuring search, type filters, pinned/others sections,
/// sketch thumbnails, swipe/menu actions, and a note-type creation sheet.
class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  void _openEditor(
    BuildContext context, {
    int? noteId,
    NoteType? initialType,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => NoteEditorScreen(
          noteId: noteId,
          initialType: initialType,
        ),
      ),
    );
  }

  void _showCreateSheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _CreateTypeTile(
                  icon: FluentIcons.note_20_filled,
                  title: context.locale.note_new_text,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openEditor(context, initialType: NoteType.text);
                  },
                ),
                8.vBox,
                _CreateTypeTile(
                  icon: FluentIcons.checkbox_checked_20_filled,
                  title: context.locale.note_new_checklist,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openEditor(context, initialType: NoteType.checklist);
                  },
                ),
                8.vBox,
                _CreateTypeTile(
                  icon: FluentIcons.draw_image_20_filled,
                  title: context.locale.note_new_drawing,
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _openEditor(context, initialType: NoteType.drawing);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _deleteWithUndo(
    BuildContext context,
    WidgetRef ref,
    NoteItem note,
  ) async {
    final notifier = ref.read(notesProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final deletedText = context.locale.note_deleted_snack;
    final undoText = context.locale.undo_button;

    await notifier.deleteNote(note.id);
    messenger
      ..clearSnackBars()
      ..showSnackBar(
        SnackBar(
          content: Text(deletedText),
          action: SnackBarAction(
            label: undoText,
            onPressed: () => notifier.restoreNote(note),
          ),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notesState = ref.watch(notesProvider);
    final pinned = notesState.pinnedNotes;
    final others = notesState.unpinnedNotes;
    final hasAnyNotes = notesState.notes.isNotEmpty;
    final hasFilterOrSearch = notesState.typeFilter != null ||
        notesState.searchQuery.trim().isNotEmpty;

    return ScaffoldShell(
      items: [
        NavbarItem(
          icon: FluentIcons.note_20_regular,
          filledIcon: FluentIcons.note_20_filled,
          titleText: context.locale.notes_screen_title,
          fab: DefaultFabButton(
            heroTag: 'notes_create_fab',
            icon: FluentIcons.add_20_filled,
            label: context.locale.create_button,
            onPressed: () => _showCreateSheet(context),
          ),
          sliverBody: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // Search bar
              DefaultSearchBar(
                hintText: context.locale.notes_search_hint,
                onSubmitted: (query) =>
                    ref.read(notesProvider.notifier).setSearchQuery(query),
              ).sliver,

              10.vSliverBox,

              // Type filter chips
              _FilterChipsRow(
                selectedType: notesState.typeFilter,
                onSelected: (type) =>
                    ref.read(notesProvider.notifier).setTypeFilter(type),
              ).sliver,

              if (notesState.isLoading)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (pinned.isEmpty && others.isEmpty)
                EmptyListIndicator(
                  info: hasAnyNotes && hasFilterOrSearch
                      ? context.locale.notes_search_empty_hint
                      : context.locale.notes_empty_hint,
                ).sliver
              else ...[
                if (pinned.isNotEmpty) ...[
                  ContentSectionHeader(
                    title: context.locale.notes_pinned_heading,
                  ).sliver,
                  SliverList.builder(
                    itemCount: pinned.length,
                    itemBuilder: (context, index) => _NoteCard(
                      note: pinned[index],
                      onTap: () =>
                          _openEditor(context, noteId: pinned[index].id),
                      onTogglePin: () => ref
                          .read(notesProvider.notifier)
                          .togglePinned(pinned[index].id),
                      onDelete: () =>
                          _deleteWithUndo(context, ref, pinned[index]),
                    ),
                  ),
                ],
                if (others.isNotEmpty) ...[
                  if (pinned.isNotEmpty)
                    ContentSectionHeader(
                      title: context.locale.notes_others_heading,
                    ).sliver
                  else
                    12.vSliverBox,
                  SliverList.builder(
                    itemCount: others.length,
                    itemBuilder: (context, index) => _NoteCard(
                      note: others[index],
                      onTap: () =>
                          _openEditor(context, noteId: others[index].id),
                      onTogglePin: () => ref
                          .read(notesProvider.notifier)
                          .togglePinned(others[index].id),
                      onDelete: () =>
                          _deleteWithUndo(context, ref, others[index]),
                    ),
                  ),
                ],
              ],

              const SliverTabsBottomPadding(),
            ],
          ),
        ),
      ],
    );
  }
}

class _FilterChipsRow extends StatelessWidget {
  const _FilterChipsRow({
    required this.selectedType,
    required this.onSelected,
  });

  final NoteType? selectedType;
  final ValueChanged<NoteType?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          FilterChip(
            label: Text(context.locale.notes_filter_all),
            selected: selectedType == null,
            onSelected: (_) => onSelected(null),
          ),
          8.hBox,
          FilterChip(
            avatar: const Icon(FluentIcons.note_16_regular, size: 16),
            label: Text(context.locale.notes_filter_text),
            selected: selectedType == NoteType.text,
            onSelected: (_) => onSelected(NoteType.text),
          ),
          8.hBox,
          FilterChip(
            avatar:
                const Icon(FluentIcons.checkbox_checked_16_regular, size: 16),
            label: Text(context.locale.notes_filter_checklist),
            selected: selectedType == NoteType.checklist,
            onSelected: (_) => onSelected(NoteType.checklist),
          ),
          8.hBox,
          FilterChip(
            avatar: const Icon(FluentIcons.draw_image_20_regular, size: 16),
            label: Text(context.locale.notes_filter_drawing),
            selected: selectedType == NoteType.drawing,
            onSelected: (_) => onSelected(NoteType.drawing),
          ),
        ],
      ),
    );
  }
}

class _CreateTypeTile extends StatelessWidget {
  const _CreateTypeTile({
    required this.icon,
    required this.title,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return RoundedContainer(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      color: colorScheme.surfaceContainer,
      onPressed: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: colorScheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: colorScheme.onPrimaryContainer, size: 20),
          ),
          12.hBox,
          Expanded(
            child: StyledText(
              title,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
          Icon(
            FluentIcons.chevron_right_16_regular,
            color: colorScheme.onSurfaceVariant,
          ),
        ],
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({
    required this.note,
    required this.onTap,
    required this.onTogglePin,
    required this.onDelete,
  });

  final NoteItem note;
  final VoidCallback onTap;
  final VoidCallback onTogglePin;
  final VoidCallback onDelete;

  IconData get _typeIcon => switch (note.noteType) {
        NoteType.text => FluentIcons.note_16_regular,
        NoteType.checklist => FluentIcons.checkbox_checked_16_regular,
        NoteType.drawing => FluentIcons.draw_image_20_regular,
      };

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cardColor = resolveNoteCardTint(context, note.colorHex);
    final accentColor = parseNoteHexColor(note.colorHex);
    final inkDoc = InkDocument.decode(note.drawingJson);
    final hasSketch = inkDoc.strokes.isNotEmpty;
    final checklist = note.noteType == NoteType.checklist
        ? ChecklistItem.decodeList(note.checklistJson)
        : const <ChecklistItem>[];

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Slidable(
          key: ValueKey('note_slide_${note.id}'),
          endActionPane: ActionPane(
            motion: const DrawerMotion(),
            children: [
              CustomSlidableAction(
                backgroundColor: colorScheme.secondaryContainer,
                foregroundColor: colorScheme.onSecondaryContainer,
                onPressed: (_) => onTogglePin(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      note.isPinned
                          ? FluentIcons.pin_off_20_filled
                          : FluentIcons.pin_20_filled,
                      size: 20,
                    ),
                    2.vBox,
                    StyledText(
                      note.isPinned
                          ? context.locale.note_unpin_action
                          : context.locale.note_pin_action,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ],
                ),
              ),
              CustomSlidableAction(
                backgroundColor: colorScheme.error,
                foregroundColor: colorScheme.onError,
                onPressed: (_) => onDelete(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.delete_20_filled, size: 20),
                    2.vBox,
                    StyledText(
                      context.locale.note_delete_action,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.onError,
                    ),
                  ],
                ),
              ),
            ],
          ),
          child: RoundedContainer(
            color: cardColor,
            circularRadius: 18,
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            onPressed: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header row: type icon, title, pin badge, menu
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (accentColor != null) ...[
                      Container(
                        width: 4,
                        height: 18,
                        margin: const EdgeInsets.only(right: 8),
                        decoration: BoxDecoration(
                          color: accentColor,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ],
                    Icon(
                      _typeIcon,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    6.hBox,
                    Expanded(
                      child: StyledText(
                        note.title.trim().isNotEmpty
                            ? note.title.trim()
                            : _fallbackTitle(context),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (note.isPinned)
                      Padding(
                        padding: const EdgeInsets.only(left: 4),
                        child: Icon(
                          FluentIcons.pin_16_filled,
                          size: 15,
                          color: colorScheme.primary,
                        ),
                      ),
                    PopupMenuButton<String>(
                      iconSize: 18,
                      padding: EdgeInsets.zero,
                      onSelected: (value) {
                        if (value == 'pin') {
                          onTogglePin();
                        } else if (value == 'delete') {
                          onDelete();
                        }
                      },
                      itemBuilder: (ctx) => [
                        PopupMenuItem(
                          value: 'pin',
                          child: Row(
                            children: [
                              Icon(
                                note.isPinned
                                    ? FluentIcons.pin_off_20_regular
                                    : FluentIcons.pin_20_regular,
                                size: 18,
                              ),
                              8.hBox,
                              Text(
                                note.isPinned
                                    ? context.locale.note_unpin_action
                                    : context.locale.note_pin_action,
                              ),
                            ],
                          ),
                        ),
                        PopupMenuItem(
                          value: 'delete',
                          child: Row(
                            children: [
                              Icon(
                                FluentIcons.delete_20_regular,
                                size: 18,
                                color: colorScheme.error,
                              ),
                              8.hBox,
                              Text(
                                context.locale.note_delete_action,
                                style: TextStyle(color: colorScheme.error),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                // Content preview by type
                if (note.noteType == NoteType.text &&
                    note.content.trim().isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 10, bottom: 6),
                    child: StyledText(
                      note.content.trim(),
                      fontSize: 13,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      isSubtitle: true,
                    ),
                  ),
                ],

                if (note.noteType == NoteType.checklist &&
                    checklist.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.only(right: 10, bottom: 6),
                    child: _ChecklistPreview(items: checklist),
                  ),
                ],

                // Drawing thumbnail (for drawing notes AND inline sketch attachments)
                if (hasSketch)
                  Padding(
                    padding: const EdgeInsets.only(right: 8, top: 4, bottom: 4),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: double.infinity,
                        height: note.noteType == NoteType.drawing ? 120 : 88,
                        child: CustomPaint(
                          painter: InkThumbnailPainter(
                            document: inkDoc,
                            backgroundColor: const Color(0xFFFCFBF8),
                            padding: const EdgeInsets.all(8),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _fallbackTitle(BuildContext context) => switch (note.noteType) {
        NoteType.text => context.locale.note_new_text,
        NoteType.checklist => context.locale.note_new_checklist,
        NoteType.drawing => context.locale.note_new_drawing,
      };
}

class _ChecklistPreview extends StatelessWidget {
  const _ChecklistPreview({required this.items});

  final List<ChecklistItem> items;

  @override
  Widget build(BuildContext context) {
    final completed = items.where((e) => e.isChecked).length;
    final total = items.length;
    final visible = items.take(3).toList();
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in visible)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Row(
              children: [
                Icon(
                  item.isChecked
                      ? FluentIcons.checkbox_checked_16_filled
                      : FluentIcons.checkbox_unchecked_16_regular,
                  size: 14,
                  color: item.isChecked
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                6.hBox,
                Expanded(
                  child: Text(
                    item.text,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      decoration:
                          item.isChecked ? TextDecoration.lineThrough : null,
                      color: item.isChecked
                          ? Theme.of(context).disabledColor
                          : colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        6.vBox,
        Row(
          children: [
            StyledText(
              '$completed / $total',
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: colorScheme.primary,
            ),
            8.hBox,
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: LinearProgressIndicator(
                  value: total == 0 ? 0 : completed / total,
                  minHeight: 4,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
