package com.mindful.android.receivers.alarm

import android.app.NotificationManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.util.Log
import android.widget.Toast
import com.mindful.android.helpers.AlarmTasksSchedulingHelper
import com.mindful.android.helpers.device.NotificationHelper
import com.mindful.android.helpers.storage.DriftDbHelper
import com.mindful.android.helpers.storage.SharedPrefsHelper
import com.mindful.android.models.HabitReminder
import com.mindful.android.utils.ThreadUtils

/**
 * BroadcastReceiver handling scheduled habit reminder triggers and notification "Mark Done" actions.
 */
class HabitReminderReceiver : BroadcastReceiver() {
    companion object {
        private const val TAG = "Mindful.HabitReminderReceiver"

        const val ACTION_TRIGGER_HABIT_REMINDER =
            "com.mindful.android.action.TRIGGER_HABIT_REMINDER"
        const val ACTION_MARK_HABIT_DONE =
            "com.mindful.android.action.MARK_HABIT_DONE"

        const val EXTRA_HABIT_ID = "com.mindful.android.extra.habitId"
        const val EXTRA_HABIT_NAME = "com.mindful.android.extra.habitName"
        const val EXTRA_MINUTE_OF_DAY = "com.mindful.android.extra.minuteOfDay"
        const val EXTRA_SLOT_INDEX = "com.mindful.android.extra.slotIndex"
        const val EXTRA_NOTIFICATION_ID = "com.mindful.android.extra.notificationId"
    }

    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        if (action != ACTION_TRIGGER_HABIT_REMINDER && action != ACTION_MARK_HABIT_DONE) return

        val appContext = context.applicationContext
        val habitId = intent.getIntExtra(EXTRA_HABIT_ID, -1)
        val habitName = intent.getStringExtra(EXTRA_HABIT_NAME).orEmpty()
        val minuteOfDay = intent.getIntExtra(EXTRA_MINUTE_OF_DAY, -1)
        val slotIndex = intent.getIntExtra(EXTRA_SLOT_INDEX, -1)
        val defaultNotificationId = if (habitId > 0 && slotIndex >= 0) {
            AlarmTasksSchedulingHelper.getHabitAlarmRequestCode(habitId, slotIndex)
        } else {
            -1
        }
        val notificationId = intent.getIntExtra(EXTRA_NOTIFICATION_ID, defaultNotificationId)

        val pendingResult = goAsync()
        Thread {
            try {
                when (action) {
                    ACTION_TRIGGER_HABIT_REMINDER -> handleTriggerReminder(
                        context = appContext,
                        habitId = habitId,
                        fallbackHabitName = habitName,
                        minuteOfDay = minuteOfDay,
                        slotIndex = slotIndex,
                        notificationId = notificationId,
                    )

                    ACTION_MARK_HABIT_DONE -> handleMarkHabitDone(
                        context = appContext,
                        habitId = habitId,
                        notificationId = notificationId,
                    )
                }
            } catch (e: Exception) {
                Log.e(TAG, "onReceive: Error handling action $action for habit $habitId", e)
                SharedPrefsHelper.insertCrashLogToPrefs(appContext, e)
            } finally {
                pendingResult.finish()
            }
        }.start()
    }

    private fun handleTriggerReminder(
        context: Context,
        habitId: Int,
        fallbackHabitName: String,
        minuteOfDay: Int,
        slotIndex: Int,
        notificationId: Int,
    ) {
        if (habitId <= 0) {
            Log.w(TAG, "handleTriggerReminder: Invalid habitId=$habitId")
            return
        }

        val savedReminder = HabitReminder.fromJsonList(
            SharedPrefsHelper.getSetHabitRemindersJson(context, null)
        ).firstOrNull { it.habitId == habitId }

        if (savedReminder == null) {
            Log.d(TAG, "handleTriggerReminder: Habit $habitId is no longer scheduled; skipping")
            return
        }

        try {
            if (!DriftDbHelper.isHabitCompletedToday(context, habitId)) {
                val resolvedNotificationId = if (notificationId > 0) {
                    notificationId
                } else {
                    AlarmTasksSchedulingHelper.getHabitAlarmRequestCode(
                        habitId = habitId,
                        slotIndex = slotIndex.coerceAtLeast(0),
                    )
                }
                val displayName = savedReminder.habitName.ifBlank { fallbackHabitName }
                    .ifBlank { "Habit" }

                NotificationHelper.pushHabitReminderNotification(
                    context = context,
                    habitId = habitId,
                    habitName = displayName,
                    notificationId = resolvedNotificationId,
                )
            } else {
                Log.d(TAG, "handleTriggerReminder: Habit $habitId already completed today")
            }
        } finally {
            if (
                minuteOfDay in 0 until 1440 &&
                slotIndex in 0 until AlarmTasksSchedulingHelper.HABIT_ALARM_SLOTS_PER_HABIT &&
                savedReminder.reminderMinutes.contains(minuteOfDay)
            ) {
                AlarmTasksSchedulingHelper.scheduleSingleHabitReminder(
                    context = context,
                    reminder = savedReminder,
                    minuteOfDay = minuteOfDay,
                    slotIndex = slotIndex,
                    fromTimeMs = System.currentTimeMillis() + 60_000L,
                )
            }
        }
    }

    private fun handleMarkHabitDone(
        context: Context,
        habitId: Int,
        notificationId: Int,
    ) {
        if (habitId <= 0) {
            Log.w(TAG, "handleMarkHabitDone: Invalid habitId=$habitId")
            return
        }

        val marked = DriftDbHelper.markHabitDoneToday(context, habitId)
        if (notificationId > 0) {
            val notificationManager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            notificationManager.cancel(notificationId)
        }

        val message = if (marked) {
            "Habit marked as done!"
        } else {
            "Could not mark habit as done"
        }

        ThreadUtils.runOnMainThread {
            Toast.makeText(context, message, Toast.LENGTH_SHORT).show()
        }
    }
}
