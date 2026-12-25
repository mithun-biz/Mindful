/*
 *
 *  *
 *  *  * Copyright (c) 2024 Mindful (https://github.com/akaMrNagar/Mindful)
 *  *  * Author : Pawan Nagar (https://github.com/akaMrNagar)
 *  *  *
 *  *  * This source code is licensed under the GPL-2.0 license license found in the
 *  *  * LICENSE file in the root directory of this source tree.
 *  *
 *
 */
package com.mindful.android.helpers

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import com.mindful.android.AppConstants
import com.mindful.android.generics.SafeServiceConnection
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.models.BedtimeSchedule
import com.mindful.android.models.HabitReminder
import com.mindful.android.models.NotificationSettings
import com.mindful.android.receivers.alarm.BedtimeRoutineReceiver
import com.mindful.android.receivers.alarm.BedtimeRoutineReceiver.Companion.EXTRA_BEDTIME_SETTINGS_JSON
import com.mindful.android.receivers.alarm.HabitReminderReceiver
import com.mindful.android.receivers.alarm.MidnightResetReceiver
import com.mindful.android.receivers.alarm.NotificationBatchReceiver
import com.mindful.android.receivers.alarm.NotificationBatchReceiver.Companion.EXTRA_NOTIFICATION_SETTINGS_JSON
import com.mindful.android.receivers.alarm.NotificationBatchReceiver.NotificationBatchWorker
import com.mindful.android.services.tracking.MindfulTrackerService
import com.mindful.android.utils.DateTimeUtils.todToTodayCal
import com.mindful.android.utils.Utils
import java.util.Calendar
import java.util.Date

/**
 * Helper class for scheduling alarm tasks related to bedtime routines, midnight resets, and habit reminders.
 */
object AlarmTasksSchedulingHelper {
    private const val TAG = "Mindful.AlarmTasksSchedulingHelper"
    private const val MIDNIGHT_RESET_ALARM_ID = 101
    private const val BEDTIME_ROUTINE_ALARM_ID = 102
    private const val NOTIFICATION_BATCH_ALARM_ID = 103
    private const val HABIT_ALARM_BASE_ID = 20_000
    const val HABIT_ALARM_SLOTS_PER_HABIT = 20


    /**
     * Schedules the midnight reset task if it is not already scheduled.
     * Which will trigger at 12 midnight every day (with delay of 3 seconds).
     *
     * @param context               The application context.
     * @param checkBeforeScheduling Flag indicating whether to check if the task is already scheduled.
     */
    fun scheduleMidnightResetTask(context: Context, checkBeforeScheduling: Boolean) {
        if (checkBeforeScheduling) {
            val intent =
                Intent(context.applicationContext, MidnightResetReceiver::class.java).setAction(
                    MidnightResetReceiver.ACTION_START_MIDNIGHT_RESET
                )
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                MIDNIGHT_RESET_ALARM_ID,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )

            if (pendingIntent != null) {
                Log.d(TAG, "scheduleMidnightTask: Midnight reset task is already scheduled")
                return
            }
        }

        val cal = Calendar.getInstance()
        cal[Calendar.HOUR_OF_DAY] = 0
        cal[Calendar.MINUTE] = 0
        cal[Calendar.SECOND] = 3 // For safe side
        cal.add(Calendar.DATE, 1)

        scheduleOrUpdateExactAlarmTask(
            context = context,
            receiverClass = MidnightResetReceiver::class.java,
            intentAction = MidnightResetReceiver.ACTION_START_MIDNIGHT_RESET,
            requestCode = MIDNIGHT_RESET_ALARM_ID,
            epochTimeMs = cal.timeInMillis
        )
        Log.d(
            TAG,
            "scheduleMidnightTask: Midnight reset task scheduled successfully for " + cal.time
        )
    }

    /**
     * Schedules the bedtime alert, start, and stop tasks based on the bedtime settings.
     *
     * @param context         The application context.
     * @param jsonBedtimeSettings The json string representation of Bedtime settings object used for scheduling.
     */
    fun scheduleBedtimeRoutineTasks(context: Context, jsonBedtimeSettings: String) {
        val bedtimeSchedule = BedtimeSchedule.fromJson(jsonBedtimeSettings)
        val extraMap = mapOf(
            EXTRA_BEDTIME_SETTINGS_JSON to jsonBedtimeSettings
        )

        val nowInMs = System.currentTimeMillis()
        var alertTimeMs = todToTodayCal(bedtimeSchedule.scheduleStartTime - 30).timeInMillis
        var startTimeMs = todToTodayCal(bedtimeSchedule.scheduleStartTime).timeInMillis
        var endTimeMs =
            todToTodayCal(bedtimeSchedule.scheduleStartTime + bedtimeSchedule.scheduleDurationInMins).timeInMillis

        // Bedtime is already ended then reschedule for the next day
        if (endTimeMs < nowInMs) {
            alertTimeMs += AppConstants.ONE_DAY_IN_MS
            startTimeMs += AppConstants.ONE_DAY_IN_MS
            endTimeMs += AppConstants.ONE_DAY_IN_MS
        }

        // If alert time is in future
        if (alertTimeMs > nowInMs) {
            scheduleOrUpdateExactAlarmTask(
                context = context,
                receiverClass = BedtimeRoutineReceiver::class.java,
                intentAction = BedtimeRoutineReceiver.ACTION_ALERT_BEDTIME,
                epochTimeMs = alertTimeMs,
                requestCode = BEDTIME_ROUTINE_ALARM_ID,
                extraMap = extraMap,
            )
        }

        // Bedtime start and stop tasks
        scheduleOrUpdateExactAlarmTask(
            context = context,
            receiverClass = BedtimeRoutineReceiver::class.java,
            intentAction = BedtimeRoutineReceiver.ACTION_START_BEDTIME,
            epochTimeMs = startTimeMs,
            requestCode = BEDTIME_ROUTINE_ALARM_ID,
            extraMap = extraMap,
        )
        scheduleOrUpdateExactAlarmTask(
            context = context,
            receiverClass = BedtimeRoutineReceiver::class.java,
            intentAction = BedtimeRoutineReceiver.ACTION_STOP_BEDTIME,
            epochTimeMs = endTimeMs,
            requestCode = BEDTIME_ROUTINE_ALARM_ID,
            extraMap = extraMap,
        )
        Log.d(
            TAG, """
                 scheduleBedtimeStartTask: Bedtime routine tasks scheduled successfully for - 
                 alert: ${if (alertTimeMs > nowInMs) "" else "(skipping) "}${Date(alertTimeMs)}
                 start: ${Date(startTimeMs)}
                 end: ${Date(endTimeMs)}
                 """.trimIndent()
        )
    }


    /**
     * Cancels both scheduled start and stop bedtime routine tasks.
     *
     * @param context The application context.
     */
    fun cancelBedtimeRoutineTasks(context: Context) {
        // Cancel the alarms
        cancelExactAlarmTasks(
            context = context,
            receiverClass = BedtimeRoutineReceiver::class.java,
            requestCode = BEDTIME_ROUTINE_ALARM_ID,
            intentActions = listOf(
                BedtimeRoutineReceiver.ACTION_ALERT_BEDTIME,
                BedtimeRoutineReceiver.ACTION_START_BEDTIME,
                BedtimeRoutineReceiver.ACTION_STOP_BEDTIME
            ),
        )

        // Let service know
        runCatching {
            if (Utils.isServiceRunning(context, MindfulTrackerService::class.java)) {
                val conn = SafeServiceConnection(context, MindfulTrackerService::class.java)
                conn.setOnConnectedCallback { service ->
                    service.getRestrictionManager.updateBedtimeApps(
                        null
                    )
                }
                conn.bindService()
                conn.unBindService()
            }
        }
        Log.d(TAG, "cancelBedtimeRoutineTasks: Bedtime routine tasks cancelled successfully")
    }

    /**
     * Schedules next future possible notification batch.
     *
     * @param context      The application context.
     * @param jsonNotificationSettings The json of Notification Settings.
     */
    fun scheduleNotificationBatchTask(context: Context, jsonNotificationSettings: String) {
        val settings = NotificationSettings.fromJson(jsonNotificationSettings)
        if (settings.schedules.isEmpty()) return

        val now = System.currentTimeMillis()
        var nextAlarmTimeMs: Long? = null

        // Find the first future TOD
        for (schedule in settings.schedules) {
            val currentTime = todToTodayCal(schedule.todMinutes).timeInMillis
            if (currentTime > now) {
                nextAlarmTimeMs = currentTime
                break
            }
        }

        // If no future TOD, schedule for the first TOD of the next day
        nextAlarmTimeMs = nextAlarmTimeMs
            ?: (todToTodayCal(settings.schedules[0].todMinutes).timeInMillis + AppConstants.ONE_DAY_IN_MS)


        scheduleOrUpdateExactAlarmTask(
            context = context,
            receiverClass = NotificationBatchReceiver::class.java,
            intentAction = NotificationBatchReceiver.ACTION_PUSH_BATCH,
            requestCode = NOTIFICATION_BATCH_ALARM_ID,
            epochTimeMs = nextAlarmTimeMs,
            extraMap = mapOf(
                EXTRA_NOTIFICATION_SETTINGS_JSON to jsonNotificationSettings
            ),
        )
        Log.d(
            TAG,
            "scheduleNotificationBatchTask: Notification batch task scheduled successfully for " + Date(
                nextAlarmTimeMs
            )
        )
    }

    /**
     * Cancels notification batch schedule task.
     *
     * @param context The application context.
     */
    fun cancelNotificationBatchTask(context: Context) {
        cancelExactAlarmTasks(
            context = context,
            receiverClass = NotificationBatchWorker::class.java,
            requestCode = NOTIFICATION_BATCH_ALARM_ID,
            intentActions = listOf(NotificationBatchReceiver.ACTION_PUSH_BATCH)
        )
        Log.d(TAG, "cancelNotificationBatchTask: Notification batch tasks cancelled successfully")
    }

    /**
     * Computes a deterministic AlarmManager request code for a habit reminder slot.
     * Base ID 20,000 prevents collisions with system alarm IDs 101, 102, and 103.
     */
    fun getHabitAlarmRequestCode(habitId: Int, slotIndex: Int): Int {
        return HABIT_ALARM_BASE_ID + (habitId * HABIT_ALARM_SLOTS_PER_HABIT) + slotIndex
    }

    /**
     * Cancels all previously scheduled habit reminder alarms recorded in SharedPreferences.
     */
    fun cancelAllHabitReminderTasks(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val existingJson = SharedPrefsHelper.getSetHabitRemindersJson(context, null)
        val existingReminders = HabitReminder.fromJsonList(existingJson)

        for (reminder in existingReminders) {
            if (reminder.habitId <= 0) continue
            val slotCount = reminder.reminderMinutes
                .distinct()
                .count { it in 0 until 1440 }
                .coerceAtMost(HABIT_ALARM_SLOTS_PER_HABIT)

            for (slotIndex in 0 until slotCount) {
                val requestCode = getHabitAlarmRequestCode(reminder.habitId, slotIndex)
                val intent = Intent(
                    context.applicationContext,
                    HabitReminderReceiver::class.java
                ).setAction(HabitReminderReceiver.ACTION_TRIGGER_HABIT_REMINDER)
                val pendingIntent = PendingIntent.getBroadcast(
                    context.applicationContext,
                    requestCode,
                    intent,
                    PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
                )
                if (pendingIntent != null) {
                    alarmManager.cancel(pendingIntent)
                    pendingIntent.cancel()
                }
            }
        }
        Log.d(TAG, "cancelAllHabitReminderTasks: Cancelled habit reminders for ${existingReminders.size} habits")
    }

    /**
     * Replaces all scheduled habit reminder alarms with the given JSON list payload.
     */
    fun scheduleHabitReminders(context: Context, jsonReminders: String) {
        cancelAllHabitReminderTasks(context)
        SharedPrefsHelper.getSetHabitRemindersJson(context, jsonReminders)

        val reminders = HabitReminder.fromJsonList(jsonReminders)
        for (reminder in reminders) {
            if (reminder.habitId <= 0) continue
            val validMinutes = reminder.reminderMinutes
                .filter { it in 0 until 1440 }
                .distinct()
                .take(HABIT_ALARM_SLOTS_PER_HABIT)

            validMinutes.forEachIndexed { slotIndex, minuteOfDay ->
                scheduleSingleHabitReminder(
                    context = context,
                    reminder = reminder,
                    minuteOfDay = minuteOfDay,
                    slotIndex = slotIndex,
                )
            }
        }
        Log.d(TAG, "scheduleHabitReminders: Synced ${reminders.size} habit reminder entries")
    }

    /**
     * Schedules the next occurrence of a single habit reminder slot.
     * Falls back safely to an inexact allow-while-idle alarm if exact alarms are denied on API 31+.
     */
    fun scheduleSingleHabitReminder(
        context: Context,
        reminder: HabitReminder,
        minuteOfDay: Int,
        slotIndex: Int,
        fromTimeMs: Long = System.currentTimeMillis(),
    ) {
        if (
            reminder.habitId <= 0 ||
            minuteOfDay !in 0 until 1440 ||
            slotIndex !in 0 until HABIT_ALARM_SLOTS_PER_HABIT
        ) {
            return
        }

        val nextTriggerMs = computeNextOccurrenceMs(
            minuteOfDay = minuteOfDay,
            scheduledDays = reminder.scheduledDays,
            fromTimeMs = fromTimeMs,
        ) ?: return

        val requestCode = getHabitAlarmRequestCode(reminder.habitId, slotIndex)
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(
            context.applicationContext,
            HabitReminderReceiver::class.java
        ).apply {
            action = HabitReminderReceiver.ACTION_TRIGGER_HABIT_REMINDER
            putExtra(HabitReminderReceiver.EXTRA_HABIT_ID, reminder.habitId)
            putExtra(HabitReminderReceiver.EXTRA_HABIT_NAME, reminder.habitName)
            putExtra(HabitReminderReceiver.EXTRA_MINUTE_OF_DAY, minuteOfDay)
            putExtra(HabitReminderReceiver.EXTRA_SLOT_INDEX, slotIndex)
            putExtra(HabitReminderReceiver.EXTRA_NOTIFICATION_ID, requestCode)
        }

        val pendingIntent = PendingIntent.getBroadcast(
            context.applicationContext,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val canUseExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }

        try {
            if (canUseExact) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    nextTriggerMs,
                    pendingIntent
                )
            } else {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    nextTriggerMs,
                    pendingIntent
                )
            }
            Log.d(
                TAG,
                "scheduleSingleHabitReminder: Scheduled habit=${reminder.habitId} slot=$slotIndex exact=$canUseExact at ${Date(nextTriggerMs)}"
            )
        } catch (e: SecurityException) {
            Log.w(TAG, "scheduleSingleHabitReminder: Exact alarm denied, falling back to inexact", e)
            alarmManager.setAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                nextTriggerMs,
                pendingIntent
            )
        }
    }

    /**
     * Computes the next trigger timestamp (epoch ms) strictly after [fromTimeMs]
     * for [minuteOfDay] (0..1439) matching [scheduledDays] where index 0 = Monday .. 6 = Sunday.
     */
    fun computeNextOccurrenceMs(
        minuteOfDay: Int,
        scheduledDays: List<Boolean>,
        fromTimeMs: Long = System.currentTimeMillis(),
    ): Long? {
        if (minuteOfDay !in 0 until 1440) return null
        if (scheduledDays.isEmpty() || scheduledDays.none { it }) return null

        val candidate = Calendar.getInstance().apply {
            timeInMillis = fromTimeMs
            set(Calendar.HOUR_OF_DAY, minuteOfDay / 60)
            set(Calendar.MINUTE, minuteOfDay % 60)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }

        for (dayOffset in 0..7) {
            if (dayOffset > 0) {
                candidate.add(Calendar.DAY_OF_YEAR, 1)
            }
            if (candidate.timeInMillis <= fromTimeMs) continue

            val zeroIndexedDay = (candidate.get(Calendar.DAY_OF_WEEK) + 5) % 7
            if (zeroIndexedDay < scheduledDays.size && scheduledDays[zeroIndexedDay]) {
                return candidate.timeInMillis
            }
        }

        return null
    }

    /**
     * Schedules or updates an alarm task with the specified parameters.
     *
     * @param context       The application context.
     * @param receiverClass The receiver class for the alarm.
     * @param intentAction  The action to be set on the intent.
     * @param requestCode   A unique identifier for this alarm, used to update or cancel it later.
     * @param epochTimeMs   The time at which the alarm should go off, in milliseconds since epoch.
     * @param extraMap         An optional map of key-value pairs to be passed as extras in the `Intent`. Value should be serialized json.  Default is `null`.
     */
    private fun scheduleOrUpdateExactAlarmTask(
        context: Context,
        receiverClass: Class<*>,
        intentAction: String,
        requestCode: Int,
        epochTimeMs: Long,
        extraMap: Map<String, String>? = null,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(context.applicationContext, receiverClass).setAction(intentAction)
        extraMap?.let {
            it.forEach { entry ->
                intent.putExtra(entry.key, entry.value)
            }
        }

        val pendingIntent = PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (alarmManager.canScheduleExactAlarms()) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    epochTimeMs,
                    pendingIntent
                )
            }
        } else {
            alarmManager.setExactAndAllowWhileIdle(
                AlarmManager.RTC_WAKEUP,
                epochTimeMs,
                pendingIntent
            )
        }
    }

    /**
     * Cancels all the exact alarm task related to the service class and the list of actions.
     *
     * @param context       The application context.
     * @param receiverClass The receiver class for the alarm.
     * @param intentActions The list of actions to be set on the intents.
     */
    private fun cancelExactAlarmTasks(
        context: Context,
        receiverClass: Class<*>,
        requestCode: Int,
        intentActions: List<String>,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

        for (action in intentActions) {
            val intent = Intent(context.applicationContext, receiverClass).setAction(action)
            val pendingIntent = PendingIntent.getBroadcast(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            alarmManager.cancel(pendingIntent)
        }
    }
}
