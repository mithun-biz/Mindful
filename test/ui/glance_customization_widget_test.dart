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
import 'package:flutter_test/flutter_test.dart';
import 'package:mindful/core/database/app_database.dart';
import 'package:mindful/core/enums/glance_card_type.dart';
import 'package:mindful/core/utils/default_models_utils.dart';
import 'package:mindful/l10n/generated/app_localizations.dart';
import 'package:mindful/providers/system/mindful_settings_provider.dart';
import 'package:mindful/providers/usage/weekly_device_usage_provider.dart';
import 'package:mindful/ui/screens/home/dashboard/customize_glance_cards.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/data_mobile_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/data_total_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards/data_wifi_glance.dart';
import 'package:mindful/ui/screens/home/dashboard/glance_cards_grid.dart';

class _FakeMindfulSettingsNotifier extends MindfulSettingsNotifier {
  _FakeMindfulSettingsNotifier([MindfulSettings? initial]) {
    if (initial != null) {
      state = initial;
    }
  }

  @override
  Future<MindfulSettings> init({bool addListenerToo = false}) async => state;
}

class _FakeWeeklyDeviceUsageNotifier extends WeeklyDeviceUsageNotifier {
  _FakeWeeklyDeviceUsageNotifier(DateTimeRange range) : super(range, const {});

  @override
  void refreshUsage() {}
}

Widget _buildTestApp({
  required _FakeMindfulSettingsNotifier settingsNotifier,
  required Widget home,
}) {
  return ProviderScope(
    overrides: [
      mindfulSettingsProvider.overrideWith((ref) => settingsNotifier),
      weeklyDeviceUsageProvider.overrideWith(
        (ref, range) => _FakeWeeklyDeviceUsageNotifier(range),
      ),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: home),
    ),
  );
}

void main() {
  void setPhoneSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  group('resolveOrderedGlanceCards', () {
    test('deduplicates, drops unknown keys, and appends missing defaults', () {
      final resolved = resolveOrderedGlanceCards(const [
        'focusLifetime',
        'unknownKey',
        'dataWifi',
        'focusLifetime',
      ]);

      expect(
        resolved,
        const [
          GlanceCardType.focusLifetime,
          GlanceCardType.dataWifi,
          GlanceCardType.dataTotal,
          GlanceCardType.dataMobile,
          GlanceCardType.focusWeekly,
          GlanceCardType.focusMonthly,
        ],
      );
    });
  });

  group('CustomizeGlanceCards sheet & GlanceCardsGrid', () {
    testWidgets('opens sheet showing all 6 glance cards and switches',
        (tester) async {
      setPhoneSurface(tester);
      final settings = _FakeMindfulSettingsNotifier(defaultMindfulSettingsModel);

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: settings,
          home: const Center(child: CustomizeGlanceCards()),
        ),
      );

      await tester.tap(find.byType(CustomizeGlanceCards));
      await tester.pumpAndSettle();

      expect(find.text('Customize glance cards'), findsOneWidget);
      expect(find.text('Total data usage'), findsOneWidget);
      expect(find.text('Mobile data usage'), findsOneWidget);
      expect(find.text('Wi-Fi data usage'), findsOneWidget);
      expect(find.text('Weekly focus time'), findsOneWidget);
      expect(find.text('Monthly focus time'), findsOneWidget);
      expect(find.text('Lifetime focus time'), findsOneWidget);
      expect(find.byType(Switch), findsNWidgets(6));
      expect(find.byType(ReorderableDragStartListener), findsNWidgets(6));
    });

    testWidgets('toggling switches off and saving persists hiddenGlanceCards',
        (tester) async {
      setPhoneSurface(tester);
      final settings = _FakeMindfulSettingsNotifier(defaultMindfulSettingsModel);

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: settings,
          home: const Center(child: CustomizeGlanceCards()),
        ),
      );

      await tester.tap(find.byType(CustomizeGlanceCards));
      await tester.pumpAndSettle();

      // Hide "Total data usage" (index 0) and "Weekly focus time" (index 3)
      final switches = find.byType(Switch);
      await tester.tap(switches.at(0));
      await tester.tap(switches.at(3));
      await tester.pump();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('Customize glance cards'), findsNothing);
      expect(
        settings.state.hiddenGlanceCards.toSet(),
        equals({
          GlanceCardType.dataTotal.key,
          GlanceCardType.focusWeekly.key,
        }),
      );
    });

    testWidgets('dragging a card reorders and Save persists glanceCardOrder',
        (tester) async {
      setPhoneSurface(tester);
      final settings = _FakeMindfulSettingsNotifier(defaultMindfulSettingsModel);

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: settings,
          home: const Center(child: CustomizeGlanceCards()),
        ),
      );

      await tester.tap(find.byType(CustomizeGlanceCards));
      await tester.pumpAndSettle();

      // Drag first card ("Total data usage") down past the second card ("Mobile data usage")
      final handles = find.byType(ReorderableDragStartListener);
      final firstCenter = tester.getCenter(handles.at(0));
      final thirdCenter = tester.getCenter(handles.at(2));

      final gesture = await tester.startGesture(firstCenter);
      await tester.pump(const Duration(milliseconds: 50));
      await gesture.moveTo(Offset(firstCenter.dx, thirdCenter.dy + 12));
      await tester.pump(const Duration(milliseconds: 100));
      await gesture.up();
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      final order = settings.state.glanceCardOrder;
      expect(order.length, 6);
      expect(
        order.indexOf(GlanceCardType.dataTotal.key),
        greaterThan(order.indexOf(GlanceCardType.dataMobile.key)),
      );
    });

    testWidgets(
        'hiding all 6 cards renders empty state with working customize button',
        (tester) async {
      setPhoneSurface(tester);
      final settings = _FakeMindfulSettingsNotifier(
        defaultMindfulSettingsModel.copyWith(
          hiddenGlanceCards: GlanceCardType.defaultKeys,
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: settings,
          home: const SingleChildScrollView(child: GlanceCardsGrid()),
        ),
      );

      expect(
        find.text('All glance cards are hidden. Tap customize to show them.'),
        findsOneWidget,
      );
      expect(find.byIcon(FluentIcons.eye_off_20_regular), findsOneWidget);

      final customizeBtn =
          find.widgetWithText(FilledButton, 'Customize glance cards');
      expect(customizeBtn, findsOneWidget);

      await tester.tap(customizeBtn);
      await tester.pumpAndSettle();

      expect(find.text('Drag cards to reorder and toggle visibility.'),
          findsOneWidget);
      // Re-enable the first data card and Save so empty state clears.
      await tester.tap(find.byType(Switch).at(0));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(
        settings.state.hiddenGlanceCards,
        isNot(contains(GlanceCardType.dataTotal.key)),
      );
      expect(find.byType(DataTotalGlance), findsOneWidget);
      expect(
        find.text('All glance cards are hidden. Tap customize to show them.'),
        findsNothing,
      );
    });

    testWidgets('Reset defaults restores default order and clears hidden cards',
        (tester) async {
      setPhoneSurface(tester);
      final customOrder = GlanceCardType.defaultKeys.reversed.toList();
      final settings = _FakeMindfulSettingsNotifier(
        defaultMindfulSettingsModel.copyWith(
          glanceCardOrder: customOrder,
          hiddenGlanceCards: [
            GlanceCardType.dataTotal.key,
            GlanceCardType.dataMobile.key,
          ],
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: settings,
          home: const Center(child: CustomizeGlanceCards()),
        ),
      );

      await tester.tap(find.byType(CustomizeGlanceCards));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Reset defaults'));
      await tester.pump();

      // All 6 switches should now be ON.
      final switches = tester.widgetList<Switch>(find.byType(Switch)).toList();
      expect(switches.every((s) => s.value), isTrue);

      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();

      expect(settings.state.glanceCardOrder, GlanceCardType.defaultKeys);
      expect(settings.state.hiddenGlanceCards, isEmpty);
    });

    testWidgets('GlanceCardsGrid respects configured order and hides cards',
        (tester) async {
      setPhoneSurface(tester);
      final settings = _FakeMindfulSettingsNotifier(
        defaultMindfulSettingsModel.copyWith(
          glanceCardOrder: const [
            'dataWifi',
            'dataTotal',
            'dataMobile',
            'focusWeekly',
            'focusMonthly',
            'focusLifetime',
          ],
          hiddenGlanceCards: const [
            'focusWeekly',
            'focusMonthly',
            'focusLifetime',
          ],
        ),
      );

      await tester.pumpWidget(
        _buildTestApp(
          settingsNotifier: settings,
          home: const SingleChildScrollView(child: GlanceCardsGrid()),
        ),
      );

      expect(find.byType(DataWifiGlance), findsOneWidget);
      expect(find.byType(DataTotalGlance), findsOneWidget);
      expect(find.byType(DataMobileGlance), findsOneWidget);

      final wifiOffset = tester.getTopLeft(find.byType(DataWifiGlance));
      final totalOffset = tester.getTopLeft(find.byType(DataTotalGlance));
      final mobileOffset = tester.getTopLeft(find.byType(DataMobileGlance));

      // Row 0: Wi-Fi (left), Total (right); Row 1: Mobile (left)
      expect(wifiOffset.dx, lessThan(totalOffset.dx));
      expect(wifiOffset.dy, equals(totalOffset.dy));
      expect(mobileOffset.dy, greaterThan(wifiOffset.dy));
    });
  });
}
