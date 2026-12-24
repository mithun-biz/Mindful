/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'dart:convert';

/// Pure domain helpers for habit scheduling, streak calculation, and reminder codecs.
class HabitStreakUtils {
  const HabitStreakUtils._();

  /// Normalizes a [DateTime] to a local date-only value (midnight).
  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Compact integer key (`YYYYMMDD`) immune to DST hour shifts.
  static int _dayKey(DateTime date) =>
      date.year * 10000 + date.month * 100 + date.day;

  /// Returns whether a habit with [scheduledDays] (Mon=0 .. Sun=6) is
  /// scheduled on [date].
  static bool isScheduledOn(List<bool> scheduledDays, DateTime date) {
    if (scheduledDays.isEmpty) return false;
    final index = date.weekday - 1; // DateTime.monday == 1 .. sunday == 7
    if (index < 0 || index >= scheduledDays.length) return false;
    return scheduledDays[index];
  }

  /// Calculates the current active streak up to [referenceDate] (defaults to now).
  ///
  /// Unscheduled days neither increment nor break the streak.
  /// If [referenceDate] itself is scheduled and not yet completed, it does not
  /// break the streak so the user retains their streak through the current day.
  static int calculateCurrentStreak({
    required List<bool> scheduledDays,
    required Set<DateTime> completedDates,
    DateTime? referenceDate,
  }) {
    if (completedDates.isEmpty || !scheduledDays.contains(true)) return 0;

    final completedKeys = completedDates.map(_dayKey).toSet();
    final today = dateOnly(referenceDate ?? DateTime.now());

    DateTime earliest = dateOnly(completedDates.first);
    for (final d in completedDates) {
      final normalized = dateOnly(d);
      if (normalized.isBefore(earliest)) earliest = normalized;
    }

    int streak = 0;
    DateTime cursor = today;

    // Count today if already completed (even if unscheduled bonus completion).
    if (completedKeys.contains(_dayKey(cursor))) {
      streak++;
    }

    // Move to yesterday and walk backward until earliest completed date.
    cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    while (!cursor.isBefore(earliest)) {
      final isDone = completedKeys.contains(_dayKey(cursor));
      final isScheduled = isScheduledOn(scheduledDays, cursor);

      if (isDone) {
        streak++;
      } else if (isScheduled) {
        break;
      }

      cursor = DateTime(cursor.year, cursor.month, cursor.day - 1);
    }

    return streak;
  }

  /// Calculates the longest historical streak from [completedDates] respecting
  /// [scheduledDays] (unscheduled days never break a streak).
  static int calculateBestStreak({
    required List<bool> scheduledDays,
    required Set<DateTime> completedDates,
  }) {
    if (completedDates.isEmpty) return 0;

    final completedKeys = completedDates.map(_dayKey).toSet();
    DateTime earliest = dateOnly(completedDates.first);
    DateTime latest = earliest;
    for (final d in completedDates) {
      final normalized = dateOnly(d);
      if (normalized.isBefore(earliest)) earliest = normalized;
      if (normalized.isAfter(latest)) latest = normalized;
    }

    int best = 0;
    int current = 0;
    DateTime cursor = earliest;

    while (!cursor.isAfter(latest)) {
      final isDone = completedKeys.contains(_dayKey(cursor));
      final isScheduled = isScheduledOn(scheduledDays, cursor);

      if (isDone) {
        current++;
        if (current > best) best = current;
      } else if (isScheduled) {
        current = 0;
      }

      cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
    }

    return best;
  }

  /// Encodes a list of reminder times (minutes since midnight, 0..1439) to JSON.
  /// Filters invalid values, deduplicates, and sorts ascending.
  static String encodeReminderTimes(List<int> minutesSinceMidnight) {
    final normalized = minutesSinceMidnight
        .where((m) => m >= 0 && m < 1440)
        .toSet()
        .toList()
      ..sort();
    return jsonEncode(normalized);
  }

  /// Safely decodes a JSON array of reminder minutes since midnight (0..1439).
  /// Returns an empty list on null/empty/malformed input.
  static List<int> decodeReminderTimes(String? jsonStr) {
    if (jsonStr == null || jsonStr.trim().isEmpty) return const [];
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is! List) return const [];
      final result = <int>{};
      for (final item in decoded) {
        if (item is int && item >= 0 && item < 1440) {
          result.add(item);
        } else if (item is num) {
          final asInt = item.toInt();
          if (asInt >= 0 && asInt < 1440) result.add(asInt);
        }
      }
      return result.toList()..sort();
    } catch (_) {
      return const [];
    }
  }
}
