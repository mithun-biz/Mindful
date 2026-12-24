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
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/note_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/models/note_content_models.dart';
import 'package:mindful/providers/productivity/notes_provider.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/screens/notes/vector_ink_canvas.dart';

/// Soft accent hex palette shared by the note editor and notes list cards.
const List<String> kNoteAccentHexPalette = [
  '#FDE68A', // Warm Amber
  '#BFDBFE', // Sky Blue
  '#BBF7D0', // Mint Green
  '#FECACA', // Soft Coral
  '#DDD6FE', // Lavender
  '#FBCFE8', // Blush Pink
  '#99F6E4', // Aqua Teal
  '#FED7AA', // Peach
];

/// Parses a `#RRGGBB` / `#AARRGGBB` hex string into a [Color], or `null`.
Color? parseNoteHexColor(String? hex) {
  if (hex == null || hex.trim().isEmpty) return null;
  var cleaned = hex.trim().replaceFirst('#', '');
  if (cleaned.length == 6) {
    cleaned = 'FF$cleaned';
  }
  if (cleaned.length != 8) return null;
  final value = int.tryParse(cleaned, radix: 16);
  return value == null ? null : Color(value);
}

/// Resolves a theme-safe card surface tint for the given [colorHex].
Color resolveNoteCardTint(BuildContext context, String? colorHex) {
  final colorScheme = Theme.of(context).colorScheme;
  final accent = parseNoteHexColor(colorHex);
  if (accent == null) return colorScheme.surfaceContainer;
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return Color.alphaBlend(
    accent.withValues(alpha: isDark ? 0.16 : 0.36),
    colorScheme.surfaceContainerLow,
  );
}

/// Unified editor for Text, Checklist, and Drawing notes, including optional
/// inline vector sketch attachments for Text and Checklist notes.
class NoteEditorScreen extends ConsumerStatefulWidget {
  const NoteEditorScreen({
    super.key,
    this.noteId,
    this.initialType,
  });

  final int? noteId;
  final NoteType? initialType;

  @override
  ConsumerState<NoteEditorScreen> createState() => _NoteEditorScreenState();
}

class _NoteEditorScreenState extends ConsumerState<NoteEditorScreen> {
  static const Object _deleteDialogHeroTag = 'note_editor_delete_dialog';

  late final TextEditingController _titleController;
  late final TextEditingController _contentController;
  final Map<String, TextEditingController> _checklistControllers = {};
  final Map<String, FocusNode> _checklistFocusNodes = {};

  NoteItem? _existingNote;
  late NoteType _noteType;
  late bool _isPinned;
  String? _colorHex;
  List<ChecklistItem> _checklistItems = [];
  String? _drawingJson;
  InkDocument _inkDocument = const InkDocument();

  bool _isDirty = false;
  bool _isSaving = false;
  bool _isDeleting = false;
  bool _allowImmediatePop = false;
  int _itemSeq = 0;

  @override
  void initState() {
    super.initState();
    final notes = ref.read(notesProvider).notes;
    final found = widget.noteId == null
        ? null
        : notes.where((n) => n.id == widget.noteId).firstOrNull;

    _existingNote = found;
    _noteType = found?.noteType ?? widget.initialType ?? NoteType.text;
    _isPinned = found?.isPinned ?? false;
    _colorHex = found?.colorHex;
    _drawingJson = found?.drawingJson;
    _inkDocument = InkDocument.decode(_drawingJson);
    _checklistItems = ChecklistItem.decodeList(found?.checklistJson);

    _titleController = TextEditingController(text: found?.title ?? '')
      ..addListener(_markDirty);
    _contentController = TextEditingController(text: found?.content ?? '')
      ..addListener(_markDirty);

    for (final item in _checklistItems) {
      _controllerForItem(item);
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    for (final c in _checklistControllers.values) {
      c.dispose();
    }
    for (final f in _checklistFocusNodes.values) {
      f.dispose();
    }
    super.dispose();
  }

  void _markDirty() {
    if (!_isDirty) {
      _isDirty = true;
    }
  }

  TextEditingController _controllerForItem(ChecklistItem item) {
    return _checklistControllers.putIfAbsent(item.id, () {
      final controller = TextEditingController(text: item.text);
      controller.addListener(() {
        final idx = _checklistItems.indexWhere((e) => e.id == item.id);
        if (idx >= 0 && _checklistItems[idx].text != controller.text) {
          _checklistItems[idx] =
              _checklistItems[idx].copyWith(text: controller.text);
          _isDirty = true;
        }
      });
      return controller;
    });
  }

  FocusNode _focusNodeForItem(String id) {
    return _checklistFocusNodes.putIfAbsent(id, FocusNode.new);
  }

  bool get _hasMeaningfulContent {
    if (_titleController.text.trim().isNotEmpty) return true;
    if (_contentController.text.trim().isNotEmpty) return true;
    if (_checklistItems.any((e) => e.text.trim().isNotEmpty)) return true;
    if (_inkDocument.strokes.isNotEmpty) return true;
    return false;
  }

  String? get _serializedDrawingJson {
    if (_inkDocument.strokes.isEmpty) return null;
    return _drawingJson ?? _inkDocument.encode();
  }

  Future<void> _saveNote() async {
    if (_isSaving || _isDeleting) return;
    if (_existingNote == null && !_hasMeaningfulContent) return;
    if (_existingNote != null && !_isDirty) return;

    _isSaving = true;
    final notifier = ref.read(notesProvider.notifier);
    final title = _titleController.text.trim();
    final content = _contentController.text;
    final checklistJson = ChecklistItem.encodeList(_checklistItems);
    final drawingJson = _serializedDrawingJson;

    try {
      if (_existingNote == null) {
        _existingNote = await notifier.createNote(
          title: title,
          noteType: _noteType,
          content: content,
          checklistJson: checklistJson,
          drawingJson: drawingJson,
          isPinned: _isPinned,
          colorHex: _colorHex,
        );
      } else {
        // Construct explicitly so cleared nullable fields (drawingJson, colorHex)
        // are persisted as null without Drift's Value<T> copyWith indirection.
        _existingNote = await notifier.updateNote(
          NoteItem(
            id: _existingNote!.id,
            title: title,
            noteType: _noteType,
            content: content,
            checklistJson: checklistJson,
            drawingJson: drawingJson,
            isPinned: _isPinned,
            colorHex: _colorHex,
            createdAt: _existingNote!.createdAt,
            updatedAt: _existingNote!.updatedAt,
          ),
        );
      }
      _isDirty = false;
    } finally {
      _isSaving = false;
    }
  }

  Future<void> _saveAndPop() async {
    await _saveNote();
    if (!mounted) return;
    setState(() => _allowImmediatePop = true);
    Navigator.of(context).pop();
  }

  Future<void> _deleteAndPop() async {
    if (_existingNote == null) {
      setState(() {
        _isDeleting = true;
        _allowImmediatePop = true;
      });
      Navigator.of(context).pop();
      return;
    }

    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: _deleteDialogHeroTag,
      title: context.locale.note_delete_action,
      info: context.locale.note_deleted_snack,
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.note_delete_action,
    );
    if (!confirmed || !mounted) return;

    _isDeleting = true;
    await ref.read(notesProvider.notifier).deleteNote(_existingNote!.id);
    if (!mounted) return;
    setState(() => _allowImmediatePop = true);
    Navigator.of(context).pop();
  }

  void _addChecklistItem() {
    _itemSeq++;
    final newItem = ChecklistItem(
      id: 'item_${DateTime.now().microsecondsSinceEpoch}_$_itemSeq',
      text: '',
      isChecked: false,
    );
    _controllerForItem(newItem);
    final node = _focusNodeForItem(newItem.id);
    setState(() {
      _checklistItems = [..._checklistItems, newItem];
      _isDirty = true;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) node.requestFocus();
    });
  }

  void _toggleChecklistItem(String id) {
    setState(() {
      _checklistItems = [
        for (final item in _checklistItems)
          item.id == id ? item.copyWith(isChecked: !item.isChecked) : item,
      ];
      _isDirty = true;
    });
  }

  void _removeChecklistItem(String id) {
    setState(() {
      _checklistItems = _checklistItems.where((e) => e.id != id).toList();
      _isDirty = true;
    });
    _checklistControllers.remove(id)?.dispose();
    _checklistFocusNodes.remove(id)?.dispose();
  }

  void _reorderChecklist(int oldIndex, int newIndex) {
    setState(() {
      final next = List<ChecklistItem>.from(_checklistItems);
      final moved = next.removeAt(oldIndex);
      next.insert(newIndex, moved);
      _checklistItems = next;
      _isDirty = true;
    });
  }

  Future<void> _editInlineSketch() async {
    final result = await showFullScreenInkCanvas(
      context,
      initialDocument: _inkDocument,
      title: _titleController.text.trim().isNotEmpty
          ? _titleController.text.trim()
          : context.locale.note_new_drawing,
    );
    if (result == null || !mounted) return;
    setState(() {
      _inkDocument = result;
      _drawingJson = result.strokes.isEmpty ? null : result.encode();
      _isDirty = true;
    });
  }

  void _removeInlineSketch() {
    setState(() {
      _inkDocument = const InkDocument();
      _drawingJson = null;
      _isDirty = true;
    });
  }

  void _openColorPickerSheet() {
    final colorScheme = Theme.of(context).colorScheme;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                StyledText(
                  context.locale.note_color_label,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
                14.vBox,
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _AccentColorCircle(
                      color: colorScheme.surfaceContainerHigh,
                      isSelected: _colorHex == null,
                      icon: FluentIcons.prohibited_16_regular,
                      onTap: () {
                        setState(() {
                          _colorHex = null;
                          _isDirty = true;
                        });
                        Navigator.of(sheetContext).pop();
                      },
                    ),
                    for (final hex in kNoteAccentHexPalette)
                      _AccentColorCircle(
                        color: parseNoteHexColor(hex) ??
                            colorScheme.surfaceContainerHigh,
                        isSelected: _colorHex == hex,
                        onTap: () {
                          setState(() {
                            _colorHex = hex;
                            _isDirty = true;
                          });
                          Navigator.of(sheetContext).pop();
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bgColor = _colorHex == null
        ? Theme.of(context).colorScheme.surface
        : resolveNoteCardTint(context, _colorHex);

    return PopScope(
      canPop: _allowImmediatePop,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _saveAndPop();
        }
      },
      child: Scaffold(
        backgroundColor: bgColor,
        appBar: AppBar(
          backgroundColor: bgColor,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: const Icon(FluentIcons.chevron_left_24_filled),
            onPressed: _saveAndPop,
          ),
          actions: [
            IconButton(
              tooltip: _isPinned
                  ? context.locale.note_unpin_action
                  : context.locale.note_pin_action,
              onPressed: () {
                setState(() {
                  _isPinned = !_isPinned;
                  _isDirty = true;
                });
              },
              icon: Icon(
                _isPinned
                    ? FluentIcons.pin_20_filled
                    : FluentIcons.pin_20_regular,
                color: _isPinned
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
            ),
            IconButton(
              tooltip: context.locale.note_color_label,
              onPressed: _openColorPickerSheet,
              icon: const Icon(FluentIcons.color_20_regular),
            ),
            if (_existingNote != null)
              IconButton(
                tooltip: context.locale.note_delete_action,
                onPressed: _deleteAndPop,
                icon: const Icon(FluentIcons.delete_20_regular),
              ),
            Padding(
              padding: const EdgeInsets.only(right: 8, left: 2),
              child: FilledButton.tonalIcon(
                onPressed: _saveAndPop,
                icon: const Icon(FluentIcons.checkmark_16_filled, size: 16),
                label: Text(context.locale.save_button),
              ),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: _noteType == NoteType.drawing
              ? _buildDrawingBody()
              : _buildScrollableBody(),
        ),
      ),
    );
  }

  Widget _buildDrawingBody() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: TextField(
            controller: _titleController,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
            decoration: InputDecoration(
              hintText: context.locale.note_title_hint,
              border: InputBorder.none,
              isDense: true,
            ),
          ),
        ),
        Expanded(
          child: VectorInkCanvas(
            initialDocument: _inkDocument,
            onChanged: (doc) {
              _inkDocument = doc;
              _drawingJson = doc.strokes.isEmpty ? null : doc.encode();
              _isDirty = true;
            },
          ),
        ),
      ],
    );
  }

  Widget _buildScrollableBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _titleController,
            style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
            decoration: InputDecoration(
              hintText: context.locale.note_title_hint,
              border: InputBorder.none,
            ),
            textCapitalization: TextCapitalization.sentences,
          ),
          const SizedBox(height: 4),
          if (_noteType == NoteType.text)
            TextField(
              controller: _contentController,
              maxLines: null,
              minLines: 8,
              keyboardType: TextInputType.multiline,
              textCapitalization: TextCapitalization.sentences,
              style: Theme.of(context).textTheme.bodyLarge,
              decoration: InputDecoration(
                hintText: context.locale.note_content_hint,
                border: InputBorder.none,
              ),
            )
          else
            _buildChecklistSection(),
          20.vBox,
          _buildInlineSketchSection(),
        ],
      ),
    );
  }

  Widget _buildChecklistSection() {
    final completed = _checklistItems.where((e) => e.isChecked).length;
    final total = _checklistItems.length;
    final colorScheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (total > 0) ...[
          Row(
            children: [
              StyledText(
                '$completed / $total',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colorScheme.primary,
              ),
              8.hBox,
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: completed / total,
                    minHeight: 5,
                  ),
                ),
              ),
            ],
          ),
          12.vBox,
        ],
        ReorderableListView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          buildDefaultDragHandles: false,
          itemCount: _checklistItems.length,
          onReorderItem: _reorderChecklist,
          itemBuilder: (context, index) {
            final item = _checklistItems[index];
            final controller = _controllerForItem(item);
            final focusNode = _focusNodeForItem(item.id);

            return Container(
              key: ValueKey(item.id),
              margin: const EdgeInsets.only(bottom: 4),
              child: Row(
                children: [
                  ReorderableDragStartListener(
                    index: index,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 8,
                      ),
                      child: Icon(
                        FluentIcons.re_order_dots_vertical_20_regular,
                        size: 18,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Checkbox(
                    value: item.isChecked,
                    onChanged: (_) => _toggleChecklistItem(item.id),
                  ),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focusNode: focusNode,
                      textCapitalization: TextCapitalization.sentences,
                      style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                            decoration: item.isChecked
                                ? TextDecoration.lineThrough
                                : null,
                            color: item.isChecked
                                ? Theme.of(context).disabledColor
                                : null,
                          ),
                      decoration: InputDecoration(
                        hintText: context.locale.note_checklist_add_item,
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onSubmitted: (_) => _addChecklistItem(),
                    ),
                  ),
                  IconButton(
                    tooltip: context.locale.dialog_button_remove,
                    onPressed: () => _removeChecklistItem(item.id),
                    icon: const Icon(
                      FluentIcons.dismiss_16_regular,
                      size: 18,
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        6.vBox,
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _addChecklistItem,
            icon: const Icon(FluentIcons.add_20_filled, size: 18),
            label: Text(context.locale.note_checklist_add_item),
          ),
        ),
      ],
    );
  }

  Widget _buildInlineSketchSection() {
    final colorScheme = Theme.of(context).colorScheme;
    final hasSketch = _inkDocument.strokes.isNotEmpty;

    if (!hasSketch) {
      return RoundedContainer(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        onPressed: _editInlineSketch,
        child: Row(
          children: [
            Icon(
              FluentIcons.draw_image_20_regular,
              color: colorScheme.primary,
            ),
            10.hBox,
            Expanded(
              child: StyledText(
                context.locale.note_new_drawing,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
            Icon(
              FluentIcons.add_20_regular,
              color: colorScheme.onSurfaceVariant,
            ),
          ],
        ),
      );
    }

    return RoundedContainer(
      padding: const EdgeInsets.all(10),
      color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: _editInlineSketch,
            borderRadius: BorderRadius.circular(12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                height: 160,
                width: double.infinity,
                child: CustomPaint(
                  painter: InkThumbnailPainter(
                    document: _inkDocument,
                    backgroundColor: const Color(0xFFFCFBF8),
                    padding: const EdgeInsets.all(10),
                  ),
                ),
              ),
            ),
          ),
          8.vBox,
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: _removeInlineSketch,
                icon: const Icon(FluentIcons.delete_16_regular, size: 16),
                label: Text(context.locale.dialog_button_remove),
              ),
              4.hBox,
              FilledButton.tonalIcon(
                onPressed: _editInlineSketch,
                icon: const Icon(FluentIcons.edit_16_filled, size: 16),
                label: Text(context.locale.note_new_drawing),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AccentColorCircle extends StatelessWidget {
  const _AccentColorCircle({
    required this.color,
    required this.isSelected,
    required this.onTap,
    this.icon,
  });

  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      customBorder: const CircleBorder(),
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(
            color: isSelected
                ? colorScheme.primary
                : colorScheme.outlineVariant,
            width: isSelected ? 2.5 : 1,
          ),
        ),
        child: isSelected
            ? Icon(
                FluentIcons.checkmark_16_filled,
                size: 18,
                color: colorScheme.primary,
              )
            : (icon != null
                ? Icon(icon, size: 18, color: colorScheme.onSurfaceVariant)
                : null),
      ),
    );
  }
}
