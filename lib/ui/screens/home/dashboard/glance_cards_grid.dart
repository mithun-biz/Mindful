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
import 'package:mindful/core/enums/glance_card_type.dart';
import 'package:mindful/core/extensions/ext_build_context.dart';
import 'package:mindful/core/extensions/ext_num.dart';
import 'package:mindful/providers/system/mindful_settings_provider.dart';
import 'package:mindful/ui/common/rounded_container.dart';
import 'package:mindful/ui/common/styled_text.dart';
import 'package:mindful/ui/screens/home/dashboard/customize_glance_cards.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/data_mobile_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/data_total_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/data_wifi_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/focus_lifetime_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/focus_monthly_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/focus_weekly_glance.dart';

class GlanceCardsGrid extends ConsumerWidget {
  const GlanceCardsGrid({super.key});

  Widget _buildCard(GlanceCardType type) {
    switch (type) {
      case GlanceCardType.dataTotal:
        return const DataTotalGlance();
      case GlanceCardType.dataMobile:
        return const DataMobileGlance();
      case GlanceCardType.dataWifi:
        return const DataWifiGlance();
      case GlanceCardType.focusWeekly:
        return const FocusWeeklyGlance();
      case GlanceCardType.focusMonthly:
        return const FocusMonthlyGlance();
      case GlanceCardType.focusLifetime:
        return const FocusLifetimeGlance();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final config = ref.watch(
      mindfulSettingsProvider.select(
        (v) => (order: v.glanceCardOrder, hidden: v.hiddenGlanceCards),
      ),
    );

    final hiddenSet = config.hidden.toSet();
    final visibleCards = resolveOrderedGlanceCards(config.order)
        .where((type) => !hiddenSet.contains(type.key))
        .toList();

    if (visibleCards.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: RoundedContainer(
          circularRadius: 14,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                FluentIcons.eye_off_20_regular,
                size: 28,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
              8.vBox,
              StyledText(
                context.locale.glance_cards_all_hidden_hint,
                fontSize: 13,
                isSubtitle: true,
                textAlign: TextAlign.center,
              ),
              12.vBox,
              FilledButton.tonalIcon(
                onPressed: () => showCustomizeGlanceCardsSheet(context),
                icon: const Icon(
                  FluentIcons.table_edit_20_regular,
                  size: 18,
                ),
                label: Text(context.locale.customize_glance_cards_title),
              ),
            ],
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        return GridView.count(
          shrinkWrap: true,
          crossAxisCount: 2,
          childAspectRatio: constraints.maxWidth / 220,
          padding: const EdgeInsets.only(top: 4),
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
          physics: const NeverScrollableScrollPhysics(),
          children: visibleCards.map(_buildCard).toList(),
        );
      },
    );
  }
}
