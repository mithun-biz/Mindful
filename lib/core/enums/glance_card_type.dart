/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

/// Configurable glance cards shown on the Dashboard tab.
enum GlanceCardType {
  dataTotal,
  dataMobile,
  dataWifi,
  focusWeekly,
  focusMonthly,
  focusLifetime;

  /// Stable persistence key used in database storage.
  String get key {
    switch (this) {
      case GlanceCardType.dataTotal:
        return 'dataTotal';
      case GlanceCardType.dataMobile:
        return 'dataMobile';
      case GlanceCardType.dataWifi:
        return 'dataWifi';
      case GlanceCardType.focusWeekly:
        return 'focusWeekly';
      case GlanceCardType.focusMonthly:
        return 'focusMonthly';
      case GlanceCardType.focusLifetime:
        return 'focusLifetime';
    }
  }

  /// Default ordered list of all glance card persistence keys.
  static const List<String> defaultKeys = [
    'dataTotal',
    'dataMobile',
    'dataWifi',
    'focusWeekly',
    'focusMonthly',
    'focusLifetime',
  ];

  /// Default JSON-encoded string of all glance card keys for DB column default.
  static const String defaultKeysJson =
      '["dataTotal","dataMobile","dataWifi","focusWeekly","focusMonthly","focusLifetime"]';

  /// Looks up a [GlanceCardType] from its stable string [key], or null if unknown.
  static GlanceCardType? fromKey(String key) {
    for (final value in GlanceCardType.values) {
      if (value.key == key) return value;
    }
    return null;
  }
}
