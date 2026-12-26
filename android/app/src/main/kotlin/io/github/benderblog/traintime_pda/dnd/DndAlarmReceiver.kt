package io.github.benderblog.traintime_pda.dnd

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Receives the class start / end alarms scheduled by [ClassDnd]. */
class DndAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ClassDnd.ACTION_CLASS_START -> ClassDnd.applyStart(context)
            ClassDnd.ACTION_CLASS_END -> ClassDnd.applyEnd(context)
        }
    }
}
