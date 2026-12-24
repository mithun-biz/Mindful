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
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/item_position.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_date_time.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/core/extensions/ext_widget.dart';
import 'package:mindful/core/utils/widget_utils.dart';
import 'package:mindful/providers/productivity/tasks_provider.dart';
import 'package:mindful/ui/common/default_fab_button.dart';
import 'package:mindful/ui/common/default_refresh_indicator.dart';
import 'package:mindful/ui/common/empty_list_indicator.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/scaffold_shell.dart';
import 'package:mindful/ui/common/sliver_tabs_bottom_padding.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/screens/tasks/task_editor_sheet.dart';
import 'package:sliver_tools/sliver_tools.dart';

/// Main screen for viewing, filtering, quick-adding, and managing tasks & subtasks.
class TasksScreen extends ConsumerWidget {
  const TasksScreen({super.key});

  DateTime? _defaultDueDateForFilter(TaskFilter filter) {
    final today = DateTime.now().startOfDay;
    return switch (filter) {
      TaskFilter.today => today,
      TaskFilter.upcoming => today.add(const Duration(days: 1)),
      TaskFilter.completed || TaskFilter.all => null,
    };
  }

  String _emptyHintForFilter(BuildContext context, TaskFilter filter) {
    return switch (filter) {
      TaskFilter.today => context.locale.tasks_empty_today_hint,
      TaskFilter.upcoming => context.locale.tasks_empty_upcoming_hint,
      TaskFilter.completed => context.locale.tasks_empty_completed_hint,
      TaskFilter.all => context.locale.tasks_empty_all_hint,
    };
  }

  String _filterLabel(BuildContext context, TaskFilter filter) {
    return switch (filter) {
      TaskFilter.today => context.locale.tasks_filter_today,
      TaskFilter.upcoming => context.locale.tasks_filter_upcoming,
      TaskFilter.completed => context.locale.tasks_filter_completed,
      TaskFilter.all => context.locale.tasks_filter_all,
    };
  }

  int _filterCount(TasksState state, TaskFilter filter) {
    final endOfToday = DateTime.now().endOfDay;
    return switch (filter) {
      TaskFilter.today => state.dueTodayCount,
      TaskFilter.upcoming => state.tasks
          .where(
            (t) =>
                !t.isCompleted &&
                (t.dueDate == null || !t.dueDate!.isBefore(endOfToday)),
          )
          .length,
      TaskFilter.completed => state.completedCount,
      TaskFilter.all => state.tasks.length,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksState = ref.watch(tasksProvider);
    final notifier = ref.read(tasksProvider.notifier);
    final filteredTasks = tasksState.filteredTasks;

    return ScaffoldShell(
      items: [
        NavbarItem(
          icon: FluentIcons.checkbox_checked_20_regular,
          filledIcon: FluentIcons.checkbox_checked_20_filled,
          titleText: context.locale.tasks_screen_title,
          fab: DefaultFabButton(
            heroTag: 'tasks.createFab',
            label: context.locale.task_create_title,
            icon: FluentIcons.add_20_filled,
            onPressed: () => showTaskEditorSheet(
              context,
              initialDueDate: _defaultDueDateForFilter(tasksState.filter),
            ),
          ),
          sliverBody: DefaultRefreshIndicator(
            onRefresh: notifier.refreshFromDb,
            child: SlidableAutoCloseBehavior(
              child: CustomScrollView(
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                slivers: [
                  /// Pending summary line
                  StyledText(
                    context.locale.task_pending_count(tasksState.pendingCount),
                    fontSize: 13,
                    isSubtitle: true,
                    fontWeight: FontWeight.w500,
                  ).sliver,

                  12.vSliverBox,

                  /// Quick-add bar
                  _QuickAddTaskBar(filter: tasksState.filter).sliver,

                  12.vSliverBox,

                  /// Filter chips
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    physics: const BouncingScrollPhysics(),
                    child: Row(
                      children: [
                        for (final filter in TaskFilter.values) ...[
                          ChoiceChip(
                            showCheckmark: false,
                            selected: tasksState.filter == filter,
                            onSelected: (_) => notifier.setFilter(filter),
                            label: Text(
                              '${_filterLabel(context, filter)} (${_filterCount(tasksState, filter)})',
                            ),
                          ),
                          8.hBox,
                        ],
                      ],
                    ),
                  ).sliver,

                  12.vSliverBox,

                  /// Task list / loading / empty state
                  SliverAnimatedSwitcher(
                    duration: 250.ms,
                    child: tasksState.isLoading && tasksState.tasks.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.symmetric(vertical: 80),
                            child: Center(child: CircularProgressIndicator()),
                          ).sliver
                        : filteredTasks.isEmpty
                            ? EmptyListIndicator(
                                isHappy: tasksState.filter == TaskFilter.today,
                                info: _emptyHintForFilter(
                                  context,
                                  tasksState.filter,
                                ),
                              ).sliver
                            : SliverList.builder(
                                key: ValueKey(tasksState.filter),
                                itemCount: filteredTasks.length,
                                itemBuilder: (context, index) {
                                  final task = filteredTasks[index];
                                  final subtasks =
                                      tasksState.subtasksFor(task.id);
                                  return _TaskRow(
                                    key: ValueKey('task_row_${task.id}'),
                                    task: task,
                                    subtasks: subtasks,
                                    position: getItemPositionInList(
                                      index,
                                      filteredTasks.length,
                                    ),
                                  );
                                },
                              ),
                  ),

                  const SliverTabsBottomPadding(),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _QuickAddTaskBar extends ConsumerStatefulWidget {
  const _QuickAddTaskBar({required this.filter});

  final TaskFilter filter;

  @override
  ConsumerState<_QuickAddTaskBar> createState() => _QuickAddTaskBarState();
}

class _QuickAddTaskBarState extends ConsumerState<_QuickAddTaskBar> {
  final _controller = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final title = _controller.text.trim();
    if (title.isEmpty || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    final notifier = ref.read(tasksProvider.notifier);
    final today = DateTime.now().startOfDay;
    final dueDate = switch (widget.filter) {
      TaskFilter.today => today,
      TaskFilter.upcoming => today.add(const Duration(days: 1)),
      TaskFilter.completed || TaskFilter.all => null,
    };

    try {
      await notifier.createTask(title: title, dueDate: dueDate);
      _controller.clear();
      if (widget.filter == TaskFilter.completed) {
        notifier.setFilter(TaskFilter.all);
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return RoundedContainer(
      circularRadius: 18,
      color: colorScheme.surfaceContainer,
      padding: const EdgeInsets.only(left: 14, right: 6, top: 4, bottom: 4),
      child: Row(
        children: [
          Icon(
            FluentIcons.add_circle_20_regular,
            color: colorScheme.primary,
            size: 20,
          ),
          10.hBox,
          Expanded(
            child: TextField(
              controller: _controller,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              decoration: InputDecoration(
                hintText: context.locale.task_title_hint,
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 10),
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: context.locale.task_create_title,
            onPressed: _isSubmitting ? null : _submit,
            icon: _isSubmitting
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(FluentIcons.arrow_up_20_filled, size: 18),
          ),
        ],
      ),
    );
  }
}

class _TaskRow extends ConsumerWidget {
  const _TaskRow({
    super.key,
    required this.task,
    required this.subtasks,
    required this.position,
  });

  final TaskItem task;
  final List<TaskSubtask> subtasks;
  final ItemPosition position;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final priorityAccent = taskPriorityColor(context, task.priority);
    final todayStart = DateTime.now().startOfDay;
    final isOverdue = !task.isCompleted &&
        task.dueDate != null &&
        task.dueDate!.isBefore(todayStart);
    final isDueToday = !task.isCompleted &&
        task.dueDate != null &&
        task.dueDate!.startOfDay == todayStart;

    final completedSubtasks = subtasks.where((s) => s.isCompleted).length;
    final totalSubtasks = subtasks.length;
    final radius = getBorderRadiusFromPosition(position);

    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: ClipRRect(
        borderRadius: radius,
        child: Slidable(
          key: ValueKey('task_slidable_${task.id}'),
          // Swipe right -> complete / uncomplete
          startActionPane: ActionPane(
            motion: const DrawerMotion(),
            extentRatio: 0.28,
            children: [
              CustomSlidableAction(
                autoClose: true,
                backgroundColor: task.isCompleted
                    ? colorScheme.secondaryContainer
                    : colorScheme.primary,
                onPressed: (_) =>
                    ref.read(tasksProvider.notifier).toggleTaskCompleted(
                          task.id,
                        ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      task.isCompleted
                          ? FluentIcons.arrow_undo_20_filled
                          : FluentIcons.checkmark_circle_20_filled,
                      color: task.isCompleted
                          ? colorScheme.onSecondaryContainer
                          : colorScheme.onPrimary,
                      size: 20,
                    ),
                    2.vBox,
                    StyledText(
                      task.isCompleted
                          ? context.locale.task_swipe_undo
                          : context.locale.task_swipe_complete,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      overflow: TextOverflow.ellipsis,
                      color: task.isCompleted
                          ? colorScheme.onSecondaryContainer
                          : colorScheme.onPrimary,
                    ),
                  ],
                ),
              ),
            ],
          ),
          // Swipe left -> delete with Undo snackbar
          endActionPane: ActionPane(
            motion: const DrawerMotion(),
            extentRatio: 0.28,
            children: [
              CustomSlidableAction(
                autoClose: true,
                backgroundColor: colorScheme.error,
                onPressed: (_) => deleteTaskWithUndo(
                  context: context,
                  ref: ref,
                  task: task,
                  subtasks: subtasks,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      FluentIcons.delete_20_filled,
                      color: colorScheme.onError,
                      size: 20,
                    ),
                    2.vBox,
                    StyledText(
                      context.locale.task_swipe_delete,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      overflow: TextOverflow.ellipsis,
                      color: colorScheme.onError,
                    ),
                  ],
                ),
              ),
            ],
          ),
          child: Material(
            color: task.isCompleted
                ? colorScheme.surfaceContainerLow
                : colorScheme.surfaceContainer,
            child: InkWell(
              onTap: () => showTaskEditorSheet(context, task: task),
              splashFactory: InkSparkle.splashFactory,
              splashColor: colorScheme.secondaryContainer,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    /// Circular completion toggle
                    GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => ref
                          .read(tasksProvider.notifier)
                          .toggleTaskCompleted(task.id),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 1, right: 12),
                        child: AnimatedContainer(
                          duration: 180.ms,
                          width: 24,
                          height: 24,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: task.isCompleted
                                ? colorScheme.primary
                                : Colors.transparent,
                            border: Border.all(
                              color: task.isCompleted
                                  ? colorScheme.primary
                                  : priorityAccent,
                              width: 2,
                            ),
                          ),
                          child: task.isCompleted
                              ? Icon(
                                  FluentIcons.checkmark_16_filled,
                                  size: 14,
                                  color: colorScheme.onPrimary,
                                )
                              : null,
                        ),
                      ),
                    ),

                    /// Content column
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            task.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              decoration: task.isCompleted
                                  ? TextDecoration.lineThrough
                                  : TextDecoration.none,
                              color: task.isCompleted
                                  ? Theme.of(context).disabledColor
                                  : colorScheme.onSurface,
                            ),
                          ),
                          if (task.notes.isNotEmpty) ...[
                            3.vBox,
                            StyledText(
                              task.notes,
                              fontSize: 12,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              isSubtitle: true,
                            ),
                          ],
                          8.vBox,

                          /// Metadata badges
                          Wrap(
                            spacing: 6,
                            runSpacing: 6,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              /// Overdue badge
                              if (isOverdue)
                                _MetadataBadge(
                                  icon: FluentIcons.warning_12_filled,
                                  label: 'Overdue',
                                  color: colorScheme.error,
                                ),

                              /// Priority dot chip
                              _PriorityBadge(
                                label: taskPriorityLabel(
                                  context,
                                  task.priority,
                                ),
                                color: priorityAccent,
                              ),

                              /// Due date chip
                              if (task.dueDate != null)
                                _MetadataBadge(
                                  icon: FluentIcons.calendar_ltr_12_regular,
                                  label: formatTaskDueDate(
                                    context,
                                    task.dueDate!,
                                  ),
                                  color: isOverdue
                                      ? colorScheme.error
                                      : isDueToday
                                          ? colorScheme.primary
                                          : colorScheme.onSurfaceVariant,
                                  tinted: isOverdue || isDueToday,
                                ),

                              /// Subtask progress badge
                              if (totalSubtasks > 0)
                                _MetadataBadge(
                                  icon: FluentIcons
                                      .task_list_square_ltr_16_regular,
                                  label: '$completedSubtasks/$totalSubtasks',
                                  color: completedSubtasks == totalSubtasks
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                  tinted: completedSubtasks == totalSubtasks,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  const _PriorityBadge({
    required this.label,
    required this.color,
  });

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          5.hBox,
          StyledText(
            label,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ],
      ),
    );
  }
}

class _MetadataBadge extends StatelessWidget {
  const _MetadataBadge({
    required this.icon,
    required this.label,
    required this.color,
    this.tinted = true,
  });

  final IconData icon;
  final String label;
  final Color color;
  final bool tinted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: tinted
            ? color.withValues(alpha: 0.14)
            : Theme.of(context).colorScheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          4.hBox,
          StyledText(
            label,
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ],
      ),
    );
  }
}
