package com.mindful.android.models

import android.util.Log
import com.mindful.android.utils.JsonUtils
import org.json.JSONArray
import org.json.JSONObject

/**
 * Represents a habit reminder schedule synced from Flutter.
 *
 * [scheduledDays] follows the Mindful weekday convention (matching `DateTimeUtils.zeroIndexedDayOfWeek`):
 * index 0 = Monday, ..., index 6 = Sunday.
 */
data class HabitReminder(
    val habitId: Int,
    val habitName: String,
    val reminderMinutes: List<Int> = emptyList(),
    val scheduledDays: List<Boolean> = DEFAULT_SCHEDULE_DAYS,
) {
    companion object {
        private const val TAG = "Mindful.HabitReminder"
        private val DEFAULT_SCHEDULE_DAYS = List(7) { true }

        fun fromJsonObject(jsonObject: JSONObject): HabitReminder {
            val parsedDays = JsonUtils.parseBooleanList(
                jsonObject.optJSONArray("scheduledDays")?.toString(),
                DEFAULT_SCHEDULE_DAYS,
            )
            val normalizedDays = if (parsedDays.size == 7) {
                parsedDays
            } else {
                DEFAULT_SCHEDULE_DAYS
            }

            return HabitReminder(
                habitId = jsonObject.optInt("habitId", -1),
                habitName = jsonObject.optString("habitName", ""),
                reminderMinutes = JsonUtils.parseIntList(
                    jsonObject.optJSONArray("reminderMinutes")?.toString(),
                    emptyList(),
                ),
                scheduledDays = normalizedDays,
            )
        }

        fun fromJsonList(json: String?): List<HabitReminder> {
            if (json.isNullOrBlank()) return emptyList()

            return try {
                val jsonArray = JSONArray(json)
                val reminders = mutableListOf<HabitReminder>()
                for (i in 0 until jsonArray.length()) {
                    val obj = jsonArray.optJSONObject(i) ?: continue
                    val reminder = fromJsonObject(obj)
                    if (reminder.habitId > 0) {
                        reminders.add(reminder)
                    }
                }
                reminders
            } catch (e: Exception) {
                Log.e(TAG, "fromJsonList: Failed to parse habit reminders JSON", e)
                emptyList()
            }
        }
    }
}
