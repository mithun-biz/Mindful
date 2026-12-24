/*
 *
 *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *
 *  * This source code is licensed under the GPL-2.0 license license found in the
 *  * LICENSE file in the root directory of this source tree.
 *
 */

import 'package:flutter_test/flutter_test.dart';
import 'package:mindful/models/habit_model.dart';

void main() {
  const everyDay = [true, true, true, true, true, true, true];
  // Mon=0, Tue=1, Wed=2, Thu=3, Fri=4, Sat=5, Sun=6
  const mwf = [true, false, true, false, true, false, false];
  const noDays = [false, false, false, false, false, false, false];

  group('HabitStreakUtils.dateOnly & isScheduledOn', () {
    test('dateOnly strips hour, minute, second, millisecond', () {
      final raw = DateTime(2026, 12, 23, 23, 59, 58, 123);
      expect(HabitStreakUtils.dateOnly(raw), DateTime(2026, 12, 23));
    });

    test('isScheduledOn maps Mon..Sun correctly and handles invalid lengths',
        () {
      // 2026-12-21 is Monday.
      expect(HabitStreakUtils.isScheduledOn(mwf, DateTime(2026, 12, 21)), true);
      expect(
          HabitStreakUtils.isScheduledOn(mwf, DateTime(2026, 12, 22)), false);
      expect(HabitStreakUtils.isScheduledOn(mwf, DateTime(2026, 12, 23)), true);
      expect(
          HabitStreakUtils.isScheduledOn(mwf, DateTime(2026, 12, 24)), false);
      expect(HabitStreakUtils.isScheduledOn(mwf, DateTime(2026, 12, 25)), true);
      expect(
          HabitStreakUtils.isScheduledOn(mwf, DateTime(2026, 12, 26)), false);
      expect(
          HabitStreakUtils.isScheduledOn(mwf, DateTime(2026, 12, 27)), false);

      expect(HabitStreakUtils.isScheduledOn(const [], DateTime(2026, 12, 21)),
          false);
      expect(HabitStreakUtils.isScheduledOn(const [true], DateTime(2026, 12, 21)),
          true);
      expect(HabitStreakUtils.isScheduledOn(const [true], DateTime(2026, 12, 22)),
          false);
    });
  });

  group('HabitStreakUtils.calculateCurrentStreak', () {
    test('returns 0 for empty logs or no scheduled days', () {
      expect(
        HabitStreakUtils.calculateCurrentStreak(
          scheduledDays: everyDay,
          completedDates: {},
          referenceDate: DateTime(2026, 12, 23),
        ),
        0,
      );
      expect(
        HabitStreakUtils.calculateCurrentStreak(
          scheduledDays: noDays,
          completedDates: {DateTime(2026, 12, 23)},
          referenceDate: DateTime(2026, 12, 23),
        ),
        0,
      );
    });

    test('counts consecutive daily completions ending today', () {
      final streak = HabitStreakUtils.calculateCurrentStreak(
        scheduledDays: everyDay,
        completedDates: {
          DateTime(2026, 12, 20, 7, 15),
          DateTime(2026, 12, 21, 9, 0),
          DateTime(2026, 12, 22, 22, 30),
          DateTime(2026, 12, 23, 6, 45),
        },
        referenceDate: DateTime(2026, 12, 23, 18, 0),
      );
      expect(streak, 4);
    });

    test('preserves yesterday streak when today is not yet completed', () {
      final streak = HabitStreakUtils.calculateCurrentStreak(
        scheduledDays: everyDay,
        completedDates: {
          DateTime(2026, 12, 20),
          DateTime(2026, 12, 21),
          DateTime(2026, 12, 22),
        },
        referenceDate: DateTime(2026, 12, 23),
      );
      expect(streak, 3);
    });

    test('resets to 0 when a scheduled day before today is missed', () {
      final streak = HabitStreakUtils.calculateCurrentStreak(
        scheduledDays: everyDay,
        completedDates: {
          DateTime(2026, 12, 19),
          DateTime(2026, 12, 20),
          DateTime(2026, 12, 21),
        },
        referenceDate: DateTime(2026, 12, 23),
      );
      expect(streak, 0);
    });

    test('stops at a missed scheduled day and counts only post-miss run', () {
      final streak = HabitStreakUtils.calculateCurrentStreak(
        scheduledDays: everyDay,
        completedDates: {
          DateTime(2026, 12, 18),
          DateTime(2026, 12, 19),
          // Missed Dec 20
          DateTime(2026, 12, 21),
          DateTime(2026, 12, 22),
          DateTime(2026, 12, 23),
        },
        referenceDate: DateTime(2026, 12, 23),
      );
      expect(streak, 3);
    });

    test('skips non-scheduled rest days without breaking streak', () {
      // M/W/F schedule:
      // Mon Dec 14, Wed Dec 16, Fri Dec 18, Mon Dec 21, Wed Dec 23
      final completed = {
        DateTime(2026, 12, 14),
        DateTime(2026, 12, 16),
        DateTime(2026, 12, 18),
        DateTime(2026, 12, 21),
      };

      // Checked on Wed Dec 23 (today not yet completed) -> 4 scheduled days kept.
      expect(
        HabitStreakUtils.calculateCurrentStreak(
          scheduledDays: mwf,
          completedDates: completed,
          referenceDate: DateTime(2026, 12, 23),
        ),
        4,
      );

      // Checked on Thu Dec 24 after missing scheduled Wed Dec 23 -> resets to 0.
      expect(
        HabitStreakUtils.calculateCurrentStreak(
          scheduledDays: mwf,
          completedDates: completed,
          referenceDate: DateTime(2026, 12, 24),
        ),
        0,
      );
    });

    test('counts bonus completion on unscheduled rest day', () {
      // Mon Dec 21 (scheduled), Tue Dec 22 (unscheduled bonus), Wed Dec 23 (scheduled)
      final streak = HabitStreakUtils.calculateCurrentStreak(
        scheduledDays: mwf,
        completedDates: {
          DateTime(2026, 12, 21),
          DateTime(2026, 12, 22),
          DateTime(2026, 12, 23),
        },
        referenceDate: DateTime(2026, 12, 23),
      );
      expect(streak, 3);
    });

    test('deduplicates multiple timestamps on the same calendar day', () {
      final streak = HabitStreakUtils.calculateCurrentStreak(
        scheduledDays: everyDay,
        completedDates: {
          DateTime(2026, 12, 22, 8, 0),
          DateTime(2026, 12, 22, 20, 0),
          DateTime(2026, 12, 23, 9, 0),
        },
        referenceDate: DateTime(2026, 12, 23),
      );
      expect(streak, 2);
    });
  });

  group('HabitStreakUtils.calculateBestStreak', () {
    test('returns 0 for empty logs and 1 for a single completion', () {
      expect(
        HabitStreakUtils.calculateBestStreak(
          scheduledDays: everyDay,
          completedDates: {},
        ),
        0,
      );
      expect(
        HabitStreakUtils.calculateBestStreak(
          scheduledDays: everyDay,
          completedDates: {DateTime(2026, 12, 1)},
        ),
        1,
      );
    });

    test('returns longest run across multiple separated streaks', () {
      final best = HabitStreakUtils.calculateBestStreak(
        scheduledDays: everyDay,
        completedDates: {
          // Run of 2
          DateTime(2026, 12, 1),
          DateTime(2026, 12, 2),
          // Miss Dec 3
          // Run of 4
          DateTime(2026, 12, 4),
          DateTime(2026, 12, 5),
          DateTime(2026, 12, 6),
          DateTime(2026, 12, 7),
          // Miss Dec 8
          // Run of 2
          DateTime(2026, 12, 9),
          DateTime(2026, 12, 10),
        },
      );
      expect(best, 4);
    });

    test('respects rest days on non-daily schedules', () {
      // M/W/F schedule:
      // Mon Dec 7, Wed Dec 9, Fri Dec 11, Mon Dec 14 => 4
      // Miss Wed Dec 16
      // Fri Dec 18, Mon Dec 21 => 2
      final best = HabitStreakUtils.calculateBestStreak(
        scheduledDays: mwf,
        completedDates: {
          DateTime(2026, 12, 7),
          DateTime(2026, 12, 9),
          DateTime(2026, 12, 11),
          DateTime(2026, 12, 14),
          DateTime(2026, 12, 18),
          DateTime(2026, 12, 21),
        },
      );
      expect(best, 4);
    });
  });

  group('HabitStreakUtils reminder time codec', () {
    test('encodes sorted, deduplicated valid minutes and round-trips', () {
      final encoded = HabitStreakUtils.encodeReminderTimes(
        [1439, 480, -1, 1440, 0, 480, 900],
      );
      expect(encoded, '[0,480,900,1439]');
      expect(
        HabitStreakUtils.decodeReminderTimes(encoded),
        [0, 480, 900, 1439],
      );
    });

    test('handles empty, null, malformed, and mixed-type JSON safely', () {
      expect(HabitStreakUtils.decodeReminderTimes(null), isEmpty);
      expect(HabitStreakUtils.decodeReminderTimes(''), isEmpty);
      expect(HabitStreakUtils.decodeReminderTimes('   '), isEmpty);
      expect(HabitStreakUtils.decodeReminderTimes('{not valid json'), isEmpty);
      expect(HabitStreakUtils.decodeReminderTimes('{"time":480}'), isEmpty);
      expect(
        HabitStreakUtils.decodeReminderTimes(
          '[1200, "bad", null, -5, 1440, 300.9, 300, 60]',
        ),
        [60, 300, 1200],
      );
    });
  });
}
