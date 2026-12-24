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
import 'package:mindful/config/app_constants.dart';
import 'package:mindful/core/enums/glance_card_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/providers/system/mindful_settings_provider.dart';
import 'package:mindful/ui/common/styled_text.dart';

/// Opens a modal bottom sheet to reorder and toggle visibility of dashboard glance cards.
Future<void> showCustomizeGlanceCardsSheet(BuildContext context) async {
  await showModalBottomSheet<void>(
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
    builder: (_) => const _CustomizeGlanceCardsSheet(),
  );
}

class CustomizeGlanceCards extends StatelessWidget {
  const CustomizeGlanceCards({super.key});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: context.locale.customize_glance_cards_title,
      icon: const Icon(FluentIcons.table_edit_20_filled),
      onPressed: () => showCustomizeGlanceCardsSheet(context),
    );
  }
}

/// Returns known [GlanceCardType] entries in [storedOrder], deduplicated,
/// with any missing enum values appended in their default order.
List<GlanceCardType> resolveOrderedGlanceCards(List<String> storedOrder) {
  final ordered = <GlanceCardType>[];
  final seen = <GlanceCardType>{};

  for (final key in storedOrder) {
    final type = GlanceCardType.fromKey(key);
    if (type != null && seen.add(type)) {
      ordered.add(type);
    }
  }

  for (final type in GlanceCardType.values) {
    if (seen.add(type)) {
      ordered.add(type);
    }
  }

  return ordered;
}

class _CustomizeGlanceCardsSheet extends ConsumerStatefulWidget {
  const _CustomizeGlanceCardsSheet();

  @override
  ConsumerState<_CustomizeGlanceCardsSheet> createState() =>
      _CustomizeGlanceCardsSheetState();
}

class _CustomizeGlanceCardsSheetState
    extends ConsumerState<_CustomizeGlanceCardsSheet> {
  late List<GlanceCardType> _order;
  late Set<String> _hidden;

  @override
  void initState() {
    super.initState();
    final settings = ref.read(mindfulSettingsProvider);
    _order = resolveOrderedGlanceCards(settings.glanceCardOrder);
    final validKeys = GlanceCardType.defaultKeys.toSet();
    _hidden = settings.hiddenGlanceCards.where(validKeys.contains).toSet();
  }

  String _labelFor(BuildContext context, GlanceCardType type) {
    switch (type) {
      case GlanceCardType.dataTotal:
        return context.locale.glance_card_data_total;
      case GlanceCardType.dataMobile:
        return context.locale.glance_card_data_mobile;
      case GlanceCardType.dataWifi:
        return context.locale.glance_card_data_wifi;
      case GlanceCardType.focusWeekly:
        return context.locale.glance_card_focus_weekly;
      case GlanceCardType.focusMonthly:
        return context.locale.glance_card_focus_monthly;
      case GlanceCardType.focusLifetime:
        return context.locale.glance_card_focus_lifetime;
    }
  }

  IconData _iconFor(GlanceCardType type) {
    switch (type) {
      case GlanceCardType.dataTotal:
        return FluentIcons.data_usage_20_regular;
      case GlanceCardType.dataMobile:
        return FluentIcons.cellular_data_1_20_regular;
      case GlanceCardType.dataWifi:
        return FluentIcons.wifi_1_20_regular;
      case GlanceCardType.focusWeekly:
        return FluentIcons.target_arrow_20_regular;
      case GlanceCardType.focusMonthly:
        return FluentIcons.calendar_ltr_20_regular;
      case GlanceCardType.focusLifetime:
        return FluentIcons.trophy_20_regular;
    }
  }

  void _onReorderItem(int oldIndex, int newIndex) {
    setState(() {
      final item = _order.removeAt(oldIndex);
      _order.insert(newIndex, item);
    });
  }

  void _resetDefaults() {
    setState(() {
      _order = List<GlanceCardType>.from(GlanceCardType.values);
      _hidden.clear();
    });
  }

  void _save() {
    ref.read(mindfulSettingsProvider.notifier).updateGlanceCardsConfig(
          order: _order.map((e) => e.key).toList(),
          hidden: _hidden.toList(),
        );
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            /// Header
            StyledText(
              context.locale.customize_glance_cards_title,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
            4.vBox,
            StyledText(
              context.locale.customize_glance_cards_subtitle,
              fontSize: 13,
              isSubtitle: true,
            ),
            8.vBox,
            Row(
              children: [
                Icon(
                  FluentIcons.info_16_regular,
                  size: 16,
                  color: colorScheme.onSurfaceVariant,
                ),
                6.hBox,
                Expanded(
                  child: StyledText(
                    context.locale.customize_glance_cards_hint,
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            12.vBox,

            /// Reorderable list of glance cards
            Flexible(
              child: ReorderableListView.builder(
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: _order.length,
                onReorderItem: _onReorderItem,
                proxyDecorator: (child, index, animation) {
                  return Material(
                    elevation: 4,
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(14),
                    child: child,
                  );
                },
                itemBuilder: (context, index) {
                  final type = _order[index];
                  final isVisible = !_hidden.contains(type.key);

                  return Padding(
                    key: ValueKey(type.key),
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Material(
                      color: colorScheme.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Row(
                          children: [
                            ReorderableDragStartListener(
                              index: index,
                              child: Padding(
                                padding: const EdgeInsets.all(8),
                                child: Icon(
                                  FluentIcons.re_order_dots_vertical_20_regular,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                            4.hBox,
                            Icon(
                              _iconFor(type),
                              size: 20,
                              color: isVisible
                                  ? colorScheme.onSurface
                                  : Theme.of(context).disabledColor,
                            ),
                            12.hBox,
                            Expanded(
                              child: StyledText(
                                _labelFor(context, type),
                                fontSize: 14,
                                fontWeight: FontWeight.w500,
                                isSubtitle: !isVisible,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            Switch(
                              value: isVisible,
                              onChanged: (value) {
                                setState(() {
                                  if (value) {
                                    _hidden.remove(type.key);
                                  } else {
                                    _hidden.add(type.key);
                                  }
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
            12.vBox,

            /// Actions
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                TextButton.icon(
                  onPressed: _resetDefaults,
                  icon: const Icon(
                    FluentIcons.arrow_reset_20_regular,
                    size: 18,
                  ),
                  label: Text(context.locale.customize_glance_cards_reset),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(context.locale.dialog_button_cancel),
                    ),
                    8.hBox,
                    FilledButton(
                      onPressed: _save,
                      child: Text(context.locale.save_button),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
