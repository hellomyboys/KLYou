package io.github.benderblog.traintime_pda.widget.classtable

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.glance.appwidget.updateAll
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

/**
 * 在课程结束时间和每天零点重新渲染课表小组件，让「已上完的课收起」「今日上完自动切明日」
 * 「第二天切回当天」无需等系统或用户操作就能自动生效。
 */
object ClassTableWidgetRefresh {
    const val ACTION_REFRESH = "io.github.benderblog.traintime_pda.widget.ACTION_REFRESH"
    private const val TAG = "[PDA ClassTableWidget][Refresh]"
    private const val PREFS_NAME = "class_table_widget_refresh"
    private const val KEY_TIMES = "times"

    fun schedule(context: Context, times: List<Long>) {
        cancelAlarms(context)
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        prefs.edit().putString(KEY_TIMES, times.joinToString(",")).apply()
        register(context, times)
    }

    /** 重启后按存下来的时间点重新注册闹钟。 */
    fun rescheduleFromPreferences(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val times = prefs.getString(KEY_TIMES, "")
            ?.split(",")?.mapNotNull { it.toLongOrNull() } ?: emptyList()
        if (times.isNotEmpty()) register(context, times)
    }

    private fun register(context: Context, times: List<Long>) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val canExact = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            alarmManager.canScheduleExactAlarms()
        } else {
            true
        }
        val now = System.currentTimeMillis()
        times.forEachIndexed { index, time ->
            if (time <= now) return@forEachIndexed
            val intent = pendingIntent(context, index)
            if (canExact) {
                alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, intent)
            } else {
                alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, intent)
            }
        }
    }

    private fun cancelAlarms(context: Context) {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val count = prefs.getString(KEY_TIMES, "")
            ?.split(",")?.count { it.isNotBlank() } ?: 0
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        for (index in 0 until count) {
            alarmManager.cancel(pendingIntent(context, index))
        }
    }

    private fun pendingIntent(context: Context, requestCode: Int): PendingIntent {
        val intent = Intent(context, ClassTableWidgetRefreshReceiver::class.java)
            .setAction(ACTION_REFRESH)
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }
}

/** 收到刷新闹钟后让所有课表小组件重新加载数据。 */
class ClassTableWidgetRefreshReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ClassTableWidgetRefresh.ACTION_REFRESH) return
        Log.i("[PDA ClassTableWidget][Refresh]", "Refresh alarm fired, updating widgets")
        val pendingResult = goAsync()
        CoroutineScope(Dispatchers.Default).launch {
            try {
                ClassTableWidget().updateAll(context)
            } catch (e: Exception) {
                Log.e("[PDA ClassTableWidget][Refresh]", "Failed to update widgets: ${e.message}", e)
            } finally {
                pendingResult.finish()
            }
        }
    }
}

/** 重启后重新注册小组件刷新闹钟。 */
class ClassTableWidgetRefreshBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            ClassTableWidgetRefresh.rescheduleFromPreferences(context)
        }
    }
}
