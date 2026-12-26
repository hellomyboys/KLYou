package io.github.benderblog.traintime_pda.dnd

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build

/**
 * Switches Do Not Disturb on and off around class intervals with AlarmManager.
 *
 * Alarms are registered ahead of time, so the switches still happen when the
 * app is not running. The filter that was active before a class is stored and
 * restored when the class ends.
 */
object ClassDnd {
    const val ACTION_CLASS_START = "io.github.benderblog.traintime_pda.dnd.ACTION_CLASS_START"
    const val ACTION_CLASS_END = "io.github.benderblog.traintime_pda.dnd.ACTION_CLASS_END"
    private const val PREFS_NAME = "class_dnd"
    private const val KEY_STARTS = "starts"
    private const val KEY_ENDS = "ends"
    private const val KEY_SAVED_FILTER = "saved_filter"

    fun schedule(context: Context, starts: List<Long>, ends: List<Long>) {
        cancelAlarms(context)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit()
            .putString(KEY_STARTS, starts.joinToString(","))
            .putString(KEY_ENDS, ends.joinToString(","))
            .apply()
        val count = minOf(starts.size, ends.size)
        for (i in 0 until count) {
            setAlarm(context, i * 2, ACTION_CLASS_START, starts[i])
            setAlarm(context, i * 2 + 1, ACTION_CLASS_END, ends[i])
        }
    }

    /** Cancels every scheduled switch and restores the filter if we changed it. */
    fun cancel(context: Context) {
        cancelAlarms(context)
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .remove(KEY_STARTS)
            .remove(KEY_ENDS)
            .apply()
        restoreFilterIfNeeded(context)
    }

    /** Re-registers the stored schedule; used after a reboot. */
    fun rescheduleFromPreferences(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val starts = prefs.getString(KEY_STARTS, "")
            ?.split(",")?.mapNotNull { it.toLongOrNull() } ?: emptyList()
        val ends = prefs.getString(KEY_ENDS, "")
            ?.split(",")?.mapNotNull { it.toLongOrNull() } ?: emptyList()
        if (starts.isEmpty()) return
        val now = System.currentTimeMillis()
        val count = minOf(starts.size, ends.size)
        for (i in 0 until count) {
            if (starts[i] > now) setAlarm(context, i * 2, ACTION_CLASS_START, starts[i])
            if (ends[i] > now) setAlarm(context, i * 2 + 1, ACTION_CLASS_END, ends[i])
        }
    }

    fun applyStart(context: Context) {
        val notificationManager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!notificationManager.isNotificationPolicyAccessGranted) return
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_SAVED_FILTER)) {
            prefs.edit()
                .putInt(KEY_SAVED_FILTER, notificationManager.currentInterruptionFilter)
                .apply()
        }
        notificationManager.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_NONE)
    }

    fun applyEnd(context: Context) {
        restoreFilterIfNeeded(context)
    }

    fun restoreFilterIfNeeded(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        if (!prefs.contains(KEY_SAVED_FILTER)) return
        val saved = prefs.getInt(KEY_SAVED_FILTER, NotificationManager.INTERRUPTION_FILTER_ALL)
        prefs.edit().remove(KEY_SAVED_FILTER).apply()
        val notificationManager =
            context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (!notificationManager.isNotificationPolicyAccessGranted) return
        // Only restore when the filter is still what we set; if the user changed
        // it manually during class, keep their choice.
        if (notificationManager.currentInterruptionFilter ==
            NotificationManager.INTERRUPTION_FILTER_NONE
        ) {
            notificationManager.setInterruptionFilter(saved)
        }
    }

    private fun cancelAlarms(context: Context) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val starts = prefs.getString(KEY_STARTS, "")
            ?.split(",")?.mapNotNull { it.toLongOrNull() } ?: emptyList()
        for (i in starts.indices) {
            alarmManager.cancel(pendingIntent(context, i * 2, ACTION_CLASS_START))
            alarmManager.cancel(pendingIntent(context, i * 2 + 1, ACTION_CLASS_END))
        }
    }

    private fun setAlarm(context: Context, requestCode: Int, action: String, triggerAt: Long) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = pendingIntent(context, requestCode, action)
        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }
        if (canExact) {
            alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, intent)
        } else {
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, intent)
        }
    }

    private fun pendingIntent(context: Context, requestCode: Int, action: String): PendingIntent {
        val intent = Intent(context, DndAlarmReceiver::class.java).setAction(action)
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}
