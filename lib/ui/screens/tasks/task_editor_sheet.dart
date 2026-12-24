/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:drift/drift.dart' show Value;
import 'package:fluentui_system_icons/fluentui_system_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mindful/config/app_constants.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/task_priority.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/providers/productivity/tasks_provider.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/dialogs/confirmation_dialog.dart';
import 'package:mindful/ui/transitions/default_hero.dart';

/// Resolves a theme-aware accent color for a [TaskPriority].
Color taskPriorityColor(BuildContext context, TaskPriority priority) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return switch (priority) {
    TaskPriority.low =>
      isDark ? const Color(0xFF2DD4BF) : const Color(0xFF0F766E),
    TaskPriority.medium =>
      isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309),
    TaskPriority.high => Theme.of(context).colorScheme.error,
  };
}

/// Returns the localized display label for a [TaskPriority].
String taskPriorityLabel(BuildContext context, TaskPriority priority) {
  return switch (priority) {
    TaskPriority.low => context.locale.task_priority_low,
    TaskPriority.medium => context.locale.task_priority_medium,
    TaskPriority.high => context.locale.task_priority_high,
  };
}

/// Formats a task due date concisely (Today, Tomorrow, Yesterday, or localized date).
String formatTaskDueDate(BuildContext context, DateTime dueDate) {
  final now = DateTime.now();
  final today = now.startOfDay;
  final date = dueDate.startOfDay;
  final diffDays = date.difference(today).inDays;

  if (diffDays == 0) return context.locale.day_today;
  if (diffDays == 1) return 'Tomorrow';
  if (diffDays == -1) return 'Yesterday';
  if (date.year != now.year) return dueDate.dateString(context);
  return dueDate.dateStringShort(context);
}

/// Deletes [task] and displays an Undo snackbar capable of restoring it with [subtasks].
///
/// Captures the notifier and [ScaffoldMessengerState] upfront so the Undo action
/// remains valid even after the originating row or bottom sheet is disposed.
Future<void> deleteTaskWithUndo({
  required BuildContext context,
  required WidgetRef ref,
  required TaskItem task,
  required List<TaskSubtask> subtasks,
}) async {
  final notifier = ref.read(tasksProvider.notifier);
  final messenger = ScaffoldMessenger.of(context);
  final colorScheme = Theme.of(context).colorScheme;
  final deletedMessage = context.locale.task_deleted_snack;
  final undoLabel = context.locale.undo_button;
  final snapshot = List<TaskSubtask>.from(subtasks);

  await notifier.deleteTask(task.id);

  messenger
    ..clearSnackBars()
    ..showSnackBar(
      SnackBar(
        dismissDirection: DismissDirection.down,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        backgroundColor: colorScheme.inverseSurface,
        content: Row(
          children: [
            Icon(
              FluentIcons.delete_20_regular,
              color: colorScheme.onInverseSurface,
              size: 20,
            ),
            12.hBox,
            Expanded(
              child: StyledText(
                deletedMessage,
                color: colorScheme.onInverseSurface,
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: undoLabel,
          textColor: colorScheme.inversePrimary,
          onPressed: () {
            notifier.restoreTask(task, subtasks: snapshot);
          },
        ),
      ),
      snackBarAnimationStyle: AnimationStyle(
        curve: Curves.easeOutBack,
        reverseCurve: Curves.easeInBack,
        duration: 300.ms,
        reverseDuration: 300.ms,
      ),
    );
}

/// Opens the modal bottom sheet for creating or editing a task.
Future<void> showTaskEditorSheet(
  BuildContext context, {
  TaskItem? task,
  DateTime? initialDueDate,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    sheetAnimationStyle: AnimationStyle(
      duration: AppConstants.defaultAnimDuration,
      curve: Curves.easeOutBack,
      reverseDuration: AppConstants.defaultAnimDuration,
      reverseCurve: Curves.easeOutBack.flipped,
    ),
    builder: (sheetContext) => TaskEditorSheet(
      task: task,
      initialDueDate: initialDueDate,
    ),
  );
}

class _SubtaskDraft {
  _SubtaskDraft({
    this.original,
    required String title,
    this.isCompleted = false,
  }) : controller = TextEditingController(text: title);

  final TaskSubtask? original;
  final TextEditingController controller;
  bool isCompleted;

  void dispose() => controller.dispose();
}

/// Modal bottom sheet allowing creation or editing of a task, its metadata, and subtasks.
class TaskEditorSheet extends ConsumerStatefulWidget {
  const TaskEditorSheet({
    super.key,
    this.task,
    this.initialDueDate,
  });

  /// Existing task when editing; `null` when creating a new task.
  final TaskItem? task;

  /// Optional prefilled due date when creating a new task.
  final DateTime? initialDueDate;

  @override
  ConsumerState<TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends ConsumerState<TaskEditorSheet> {
  late final TextEditingController _titleController;
  late final TextEditingController _notesController;
  late final TextEditingController _newSubtaskController;
  final FocusNode _newSubtaskFocus = FocusNode();

  DateTime? _dueDate;
  late TaskPriority _priority;
  final List<_SubtaskDraft> _subtasks = [];
  final List<int> _removedSubtaskIds = [];
  String? _titleError;
  bool _isSaving = false;

  bool get _isEditing => widget.task != null;
  String get _deleteHeroTag => 'tasks.delete_task_${widget.task?.id ?? "new"}';

  @override
  void initState() {
    super.initState();
    final task = widget.task;
    _titleController = TextEditingController(text: task?.title ?? '');
    _notesController = TextEditingController(text: task?.notes ?? '');
    _newSubtaskController = TextEditingController();
    _dueDate = task?.dueDate ?? widget.initialDueDate;
    _priority = task?.priority ?? TaskPriority.medium;

    if (task != null) {
      final existingSubs = ref.read(tasksProvider).subtasksFor(task.id);
      for (final sub in existingSubs) {
        _subtasks.add(
          _SubtaskDraft(
            original: sub,
            title: sub.title,
            isCompleted: sub.isCompleted,
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _notesController.dispose();
    _newSubtaskController.dispose();
    _newSubtaskFocus.dispose();
    for (final sub in _subtasks) {
      sub.dispose();
    }
    super.dispose();
  }

  void _addDraftSubtask() {
    final text = _newSubtaskController.text.trim();
    if (text.isEmpty) return;

    setState(() {
      _subtasks.add(_SubtaskDraft(title: text));
      _newSubtaskController.clear();
    });
    _newSubtaskFocus.requestFocus();
  }

  void _removeDraftSubtask(int index) {
    final draft = _subtasks[index];
    setState(() {
      if (draft.original != null) {
        _removedSubtaskIds.add(draft.original!.id);
      }
      _subtasks.removeAt(index);
    });
    draft.dispose();
  }

  Future<void> _pickDueDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? now,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked.dateOnly);
    }
  }

  Future<void> _save() async {
    if (_isSaving) return;

    final title = _titleController.text.trim();
    if (title.isEmpty) {
      setState(() => _titleError = context.locale.task_title_hint);
      return;
    }

    // Flush any pending text typed in the "Add a subtask" input field.
    final pendingSubtask = _newSubtaskController.text.trim();
    if (pendingSubtask.isNotEmpty) {
      _subtasks.add(_SubtaskDraft(title: pendingSubtask));
      _newSubtaskController.clear();
    }

    setState(() {
      _isSaving = true;
      _titleError = null;
    });

    final notifier = ref.read(tasksProvider.notifier);
    final notes = _notesController.text.trim();

    try {
      if (_isEditing) {
        final existing = widget.task!;
        await notifier.updateTask(
          existing.copyWith(
            title: title,
            notes: notes,
            dueDate: Value(_dueDate),
            priority: _priority,
          ),
        );

        for (final removedId in _removedSubtaskIds) {
          await notifier.deleteSubtask(removedId, existing.id);
        }

        for (final draft in _subtasks) {
          final subTitle = draft.controller.text.trim();
          final original = draft.original;
          if (original == null) {
            if (subTitle.isEmpty) continue;
            final created = await notifier.addSubtask(
              taskId: existing.id,
              title: subTitle,
            );
            if (draft.isCompleted) {
              await notifier.toggleSubtaskCompleted(created.id, existing.id);
            }
          } else if (subTitle.isEmpty) {
            await notifier.deleteSubtask(original.id, existing.id);
          } else if (subTitle != original.title ||
              draft.isCompleted != original.isCompleted) {
            await notifier.updateSubtask(
              original.copyWith(
                title: subTitle,
                isCompleted: draft.isCompleted,
              ),
            );
          }
        }
      } else {
        final created = await notifier.createTask(
          title: title,
          notes: notes,
          dueDate: _dueDate,
          priority: _priority,
        );

        for (final draft in _subtasks) {
          final subTitle = draft.controller.text.trim();
          if (subTitle.isEmpty) continue;
          final sub = await notifier.addSubtask(
            taskId: created.id,
            title: subTitle,
          );
          if (draft.isCompleted) {
            await notifier.toggleSubtaskCompleted(sub.id, created.id);
          }
        }
      }

      if (mounted) Navigator.of(context).pop();
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _confirmAndDelete() async {
    final task = widget.task;
    if (task == null) return;

    final confirmed = await showConfirmationDialog(
      context: context,
      heroTag: _deleteHeroTag,
      title: context.locale.task_swipe_delete,
      info: 'Delete "${task.title}"? You can undo this right after.',
      icon: FluentIcons.delete_20_filled,
      positiveLabel: context.locale.task_swipe_delete,
    );

    if (!confirmed || !mounted) return;

    final subtasks = ref.read(tasksProvider).subtasksFor(task.id);
    await deleteTaskWithUndo(
      context: context,
      ref: ref,
      task: task,
      subtasks: subtasks,
    );
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final viewInsetsBottom = MediaQuery.viewInsetsOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.92;
    final today = DateTime.now().startOfDay;
    final tomorrow = today.add(const Duration(days: 1));
    final selectedDate = _dueDate?.startOfDay;
    final isTodaySelected = selectedDate == today;
    final isTomorrowSelected = selectedDate == tomorrow;
    final isCustomDateSelected =
        selectedDate != null && !isTodaySelected && !isTomorrowSelected;

    return Padding(
      padding: EdgeInsets.only(bottom: viewInsetsBottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            /// Sheet header
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
              child: Row(
                children: [
                  Expanded(
                    child: StyledText(
                      _isEditing
                          ? context.locale.task_edit_title
                          : context.locale.task_create_title,
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_isEditing)
                    DefaultHero(
                      tag: _deleteHeroTag,
                      child: IconButton(
                        tooltip: context.locale.task_swipe_delete,
                        icon: Icon(
                          FluentIcons.delete_20_regular,
                          color: colorScheme.error,
                        ),
                        onPressed: _isSaving ? null : _confirmAndDelete,
                      ),
                    ),
                  IconButton(
                    tooltip: context.locale.dialog_button_cancel,
                    icon: const Icon(FluentIcons.dismiss_20_regular),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),

            /// Scrollable form body
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    /// Title input
                    TextField(
                      controller: _titleController,
                      autofocus: !_isEditing,
                      textCapitalization: TextCapitalization.sentences,
                      textInputAction: TextInputAction.next,
                      onChanged: (_) {
                        if (_titleError != null) {
                          setState(() => _titleError = null);
                        }
                      },
                      decoration: InputDecoration(
                        labelText: context.locale.task_title_label,
                        hintText: context.locale.task_title_hint,
                        errorText: _titleError,
                        filled: true,
                        fillColor: colorScheme.surfaceContainer,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    12.vBox,

                    /// Notes input
                    TextField(
                      controller: _notesController,
                      textCapitalization: TextCapitalization.sentences,
                      minLines: 2,
                      maxLines: 5,
                      decoration: InputDecoration(
                        labelText: context.locale.task_notes_label,
                        hintText: context.locale.task_notes_hint,
                        filled: true,
                        fillColor: colorScheme.surfaceContainer,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    18.vBox,

                    /// Due date quick chips
                    Row(
                      children: [
                        StyledText(
                          context.locale.task_due_date_label,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                        ),
                        const Spacer(),
                        StyledText(
                          _dueDate == null
                              ? context.locale.task_no_due_date
                              : formatTaskDueDate(context, _dueDate!),
                          fontSize: 12,
                          isSubtitle: _dueDate == null,
                          color: _dueDate != null ? colorScheme.primary : null,
                          fontWeight: _dueDate != null ? FontWeight.w600 : null,
                        ),
                      ],
                    ),
                    8.vBox,
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ChoiceChip(
                          showCheckmark: false,
                          avatar: const Icon(
                            FluentIcons.calendar_today_16_regular,
                            size: 16,
                          ),
                          label: Text(context.locale.day_today),
                          selected: isTodaySelected,
                          onSelected: (_) => setState(() => _dueDate = today),
                        ),
                        ChoiceChip(
                          showCheckmark: false,
                          avatar: const Icon(
                            FluentIcons.calendar_arrow_right_16_regular,
                            size: 16,
                          ),
                          label: const Text('Tomorrow'),
                          selected: isTomorrowSelected,
                          onSelected: (_) =>
                              setState(() => _dueDate = tomorrow),
                        ),
                        ChoiceChip(
                          showCheckmark: false,
                          avatar: const Icon(
                            FluentIcons.calendar_ltr_16_regular,
                            size: 16,
                          ),
                          label: Text(
                            isCustomDateSelected
                                ? formatTaskDueDate(context, _dueDate!)
                                : 'Pick date',
                          ),
                          selected: isCustomDateSelected,
                          onSelected: (_) => _pickDueDate(),
                        ),
                        if (_dueDate != null)
                          ActionChip(
                            avatar: Icon(
                              FluentIcons.dismiss_circle_16_regular,
                              size: 16,
                              color: colorScheme.onSurfaceVariant,
                            ),
                            label: Text(context.locale.task_clear_due_date),
                            onPressed: () => setState(() => _dueDate = null),
                          ),
                      ],
                    ),
                    18.vBox,

                    /// Priority selector
                    StyledText(
                      context.locale.task_priority_label,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: colorScheme.primary,
                    ),
                    8.vBox,
                    Row(
                      children: [
                        for (var i = 0; i < TaskPriority.values.length; i++) ...[
                          if (i > 0) 8.hBox,
                          Expanded(
                            child: _PriorityOptionTile(
                              priority: TaskPriority.values[i],
                              selected: _priority == TaskPriority.values[i],
                              onTap: () => setState(
                                () => _priority = TaskPriority.values[i],
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    18.vBox,

                    /// Inline subtasks editor
                    Row(
                      children: [
                        StyledText(
                          context.locale.task_subtasks_label,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: colorScheme.primary,
                        ),
                        if (_subtasks.isNotEmpty) ...[
                          8.hBox,
                          StyledText(
                            '${_subtasks.where((s) => s.isCompleted).length}/${_subtasks.length}',
                            fontSize: 12,
                            isSubtitle: true,
                            fontWeight: FontWeight.w500,
                          ),
                        ],
                      ],
                    ),
                    8.vBox,

                    /// Existing & drafted subtask rows
                    if (_subtasks.isNotEmpty)
                      RoundedContainer(
                        circularRadius: 16,
                        color: colorScheme.surfaceContainer,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Column(
                          children: [
                            for (var i = 0; i < _subtasks.length; i++)
                              _SubtaskEditorRow(
                                draft: _subtasks[i],
                                onToggle: () => setState(
                                  () => _subtasks[i].isCompleted =
                                      !_subtasks[i].isCompleted,
                                ),
                                onDelete: () => _removeDraftSubtask(i),
                              ),
                          ],
                        ),
                      ),
                    if (_subtasks.isNotEmpty) 8.vBox,

                    /// Add subtask input
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _newSubtaskController,
                            focusNode: _newSubtaskFocus,
                            textCapitalization: TextCapitalization.sentences,
                            textInputAction: TextInputAction.done,
                            onSubmitted: (_) => _addDraftSubtask(),
                            decoration: InputDecoration(
                              hintText: context.locale.task_add_subtask_hint,
                              isDense: true,
                              filled: true,
                              fillColor: colorScheme.surfaceContainer,
                              prefixIcon: const Icon(
                                FluentIcons.checkbox_unchecked_20_regular,
                                size: 18,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        8.hBox,
                        IconButton.filledTonal(
                          tooltip: context.locale.task_add_subtask_hint,
                          onPressed: _addDraftSubtask,
                          icon: const Icon(FluentIcons.add_20_filled),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            /// Pinned footer actions
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
              child: SafeArea(
                top: false,
                child: Row(
                  children: [
                    if (_isEditing)
                      TextButton.icon(
                        onPressed: _isSaving ? null : _confirmAndDelete,
                        style: TextButton.styleFrom(
                          foregroundColor: colorScheme.error,
                        ),
                        icon: const Icon(FluentIcons.delete_20_regular),
                        label: Text(context.locale.task_swipe_delete),
                      )
                    else
                      TextButton(
                        onPressed: _isSaving
                            ? null
                            : () => Navigator.of(context).pop(),
                        child: Text(context.locale.dialog_button_cancel),
                      ),
                    const Spacer(),
                    FilledButton.icon(
                      onPressed: _isSaving ? null : _save,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(FluentIcons.checkmark_20_filled),
                      label: Text(context.locale.save_button),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PriorityOptionTile extends StatelessWidget {
  const _PriorityOptionTile({
    required this.priority,
    required this.selected,
    required this.onTap,
  });

  final TaskPriority priority;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = taskPriorityColor(context, priority);
    final colorScheme = Theme.of(context).colorScheme;

    return Material(
      color: selected
          ? accent.withValues(alpha: 0.16)
          : colorScheme.surfaceContainer,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: selected ? accent : colorScheme.outlineVariant,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                  color: accent,
                  shape: BoxShape.circle,
                ),
              ),
              6.hBox,
              Flexible(
                child: StyledText(
                  taskPriorityLabel(context, priority),
                  fontSize: 13,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? accent : colorScheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SubtaskEditorRow extends StatelessWidget {
  const _SubtaskEditorRow({
    required this.draft,
    required this.onToggle,
    required this.onDelete,
  });

  final _SubtaskDraft draft;
  final VoidCallback onToggle;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Row(
        children: [
          Checkbox(
            value: draft.isCompleted,
            onChanged: (_) => onToggle(),
            visualDensity: VisualDensity.compact,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6),
            ),
          ),
          Expanded(
            child: TextField(
              controller: draft.controller,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(
                fontSize: 14,
                decoration: draft.isCompleted
                    ? TextDecoration.lineThrough
                    : TextDecoration.none,
                color: draft.isCompleted
                    ? Theme.of(context).disabledColor
                    : colorScheme.onSurface,
              ),
              decoration: const InputDecoration(
                isDense: true,
                border: InputBorder.none,
                contentPadding: EdgeInsets.symmetric(vertical: 8),
              ),
            ),
          ),
          IconButton(
            tooltip: context.locale.task_swipe_delete,
            visualDensity: VisualDensity.compact,
            icon: Icon(
              FluentIcons.dismiss_16_regular,
              size: 18,
              color: colorScheme.onSurfaceVariant,
            ),
            onPressed: onDelete,
          ),
        ],
      ),
    );
  }
}
