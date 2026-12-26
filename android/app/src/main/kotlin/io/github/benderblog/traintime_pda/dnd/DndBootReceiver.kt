package io.github.benderblog.traintime_pda.dnd

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/** Re-registers the class Do Not Disturb alarms after a reboot. */
class DndBootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) {
            ClassDnd.rescheduleFromPreferences(context)
        }
    }
}
